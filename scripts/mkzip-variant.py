#!/usr/bin/env python3
"""WSL: ONE test zip for all six Galaxy Tab 2 models (docs/VARIANTS.md). No device access.
mkzip-variant.py <dir with boot-p5113|p5100|p3110|p3100-b3-magisk.img> <RAW system.img> <out.zip>   |   mkzip-variant.py --selftest [10w|10g|7w|7g|refuse] (run the parts at the same time to save time)
Data layouts: largest that fits, for 32, 16 and 8 GB."""
import sys, os, glob, gzip, hashlib, zipfile, subprocess, tempfile
H = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); UB = H + '/tools/install-zip/update-binary-variants'
FD = os.environ.get('F2FS_DIR') or os.path.join('/'.join(H.split('/')[:5]), 'flash-stage/f2fs-data')
BP = 8388608; LAY = [(27917287424, FD + '-27917287424'), (12943604736, FD), (12616466432, FD + '-12616466432'), (12079595520, FD + '-12079595520'), (4831838208, FD + '-4831838208')]
# key = inch + w (Wi-Fi) or g (3G), as in update-binary-variants
MODELS = {'10w': ('GT-P5110 or GT-P5113 (10-inch, Wi-Fi)', 'p5113'), '10g': ('GT-P5100 (10-inch, 3G)', 'p5100'), '7w': ('GT-P3110 or GT-P3113 (7-inch, Wi-Fi)', 'p3110'), '7g': ('GT-P3100 (7-inch, 3G)', 'p3100')}
sha = lambda b: hashlib.sha256(b).hexdigest()

def fsha(p):
    h = hashlib.sha256()
    with open(p, 'rb') as f:
        for b in iter(lambda: f.read(1 << 20), b''): h.update(b)
    return h.hexdigest()

def mk(bootdir, system, out, piece=64):
    boots = {k: f'{bootdir}/boot-{f}-b3-magisk.img' for k, (_, f) in MODELS.items()}
    for b in boots.values(): assert open(b, 'rb').read(8) == b'ANDROID!' and os.path.getsize(b) <= BP, 'not a boot image or too large'
    assert len({fsha(b) for b in boots.values()}) == 4, 'two models have the same boot image'
    assert open(system, 'rb').read(4) != b'\x3a\xff\x26\xed', 'system image is sparse'
    lay = []
    for size, d in LAY:
        b = gzip.open(d + '/f2fs-data.bin.gz').read(); m = open(d + '/f2fs-data.map').read().replace('\r', ''); h = open(d + '/f2fs-data.sha').read().strip()
        assert sha(b) == h and m.split()[0] == '0' and sum(int(l.split()[1]) for l in m.splitlines()) * 4096 == len(b), 'layout damaged'
        n = int.from_bytes(b[1060:1068], 'little') * 4096; assert n <= size < n + (4 << 20), ('layout size', size, n)
        lay.append((size, b, m, h, sha(b[1024:1148])))
    info = f'name=LineageOS 24.0 BETA 3 for Galaxy Tab 2 P5110 (P5113, P5100, P3110, P3113, P3100: test only)\nboot_part={BP}\nsystem_size={os.path.getsize(system)}\nsystem_sha={fsha(system)}\n'
    info += ''.join(f'model_{k}={MODELS[k][0]}\nboot_size_{k}={os.path.getsize(b)}\nboot_sha_{k}={fsha(b)}\n' for k, b in boots.items())
    ps = []
    with open(system, 'rb') as f:
        while b := f.read(piece << 20): ps.append((len(b), sha(b)))
    info += f'piece_mb={piece}\npieces={len(ps)}\n' + ''.join(f'piece_size_{i}={n}\npiece_sha_{i}={h}\n' for i, (n, h) in enumerate(ps))
    info += 'layouts=' + ' '.join(str(i) for i in range(len(lay))) + '\n' + ''.join(f'size_{i}={x[0]}\nid_{i}={x[4]}\nsha_{i}={x[3]}\n' for i, x in enumerate(lay))
    def head(z, inf):
        z.writestr('META-INF/com/google/android/update-binary', open(UB, 'rb').read().replace(b'\r\n', b'\n')); z.writestr('META-INF/com/google/android/updater-script', '# see update-binary\n')
        z.writestr('install.info', inf)
        for i, x in enumerate(lay): z.writestr(f'f2fs_{i}.map', x[2]); z.writestr(f'f2fs_{i}.bin', x[1])
    with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED, compresslevel=6, allowZip64=False) as z:
        head(z, info); [z.write(b, f'boot_{k}.img') for k, b in boots.items()]
        with open(system, 'rb') as f:
            for i in range(len(ps)): z.writestr(f'system_{i}.img', f.read(piece << 20))
    with zipfile.ZipFile(out[:-4] + '-format-data.zip', 'w', zipfile.ZIP_DEFLATED) as z:
        head(z, info.replace('name=', 'name=Format /data for ', 1) + 'only=data\n')
    print(out, os.path.getsize(out)); return lay

def selftest(only=''):
    import time; bad = 0; bb = subprocess.run('command -v busybox', shell=True, capture_output=True, text=True).stdout.strip(); sh = [bb, 'ash'] if bb else ['sh']; print('shell:', sh)
    with tempfile.TemporaryDirectory(dir=os.path.expanduser('~')) as t:
        os.mkdir(t + '/by'); system = t + '/s'; boot = {k: f'{t}/boot-{f}-b3-magisk.img' for k, (_, f) in MODELS.items()}
        for b in boot.values(): open(b, 'wb').write(b'ANDROID!' + os.urandom(5000000))
        open(system, 'wb').write(os.urandom(4194304 + 40960)); lays = mk(t, system, t + '/z.zip', 1); W = ' androidboot.carrier=wifi-only x=1'; X = ' androidboot.carrier=XEF x=1'
        def run(name, key, dev, cmd, want, data=12943604736, sysp=1468006400, bootp=BP, lay=None, keep=False, kind='', fresh=True, gone='', side=''):
            nonlocal bad
            t0 = time.time()
            if fresh:
                for f, n in (('FACTORYFS', sysp), ('KERNEL', bootp), ('DATAFS', data)):
                    open(f'{t}/by/{f}', 'wb').close(); os.truncate(f'{t}/by/{f}', n)
                with open(t + '/by/DATAFS', 'r+b') as f: f.write(b'old data')
            if gone: os.remove(f'{t}/by/{gone}')
            open(t + '/cl', 'w').write(cmd); z = f'{t}/z{kind}.zip'; open(t + '/ub', 'wb').write(zipfile.ZipFile(z).read('META-INF/com/google/android/update-binary').replace(b'\n', b'\nsync() { :; } # test only: a real sync waits for every other write in WSL\n', 1)); log = open(t + '/log', 'w+')
            r = subprocess.run(sh + [t + '/ub', '3', str(log.fileno()), z], pass_fds=[log.fileno()], stdin=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60, env=dict(os.environ, P5110_TEST_WAIT='0', P5110_TEST_DEV=dev, P5110_TEST_TMP=t, P5110_TEST_BY=t + '/by', P5110_TEST_CMDLINE=t + '/cl', P5110_TEST_SIDE=side)).returncode
            log.seek(0); L = log.read(); now = open(t + '/by/KERNEL', 'rb').read(5000008) if gone != 'KERNEL' else b''; wrote = [k for k in boot if now == open(boot[k], 'rb').read()]; ok = r == want and wrote == ([key] if want == 0 and not kind else [])
            if want == 0: ok = ok and 'Found: ' + MODELS[key][0] in L
            if want and gone != 'KERNEL': ok = ok and not any(now)
            if want: ok = ok and not any(open(t + '/by/FACTORYFS', 'rb').read(4096) if gone != 'FACTORYFS' else b'')
            with open(t + '/by/DATAFS', 'rb') as f:
                f.seek(1024); got = sha(f.read(124)); f.seek(0); old = f.read(8) == b'old data'
            if want: ok = ok and old and 'Nothing was changed' in L
            if lay is not None: ok = ok and got == lays[lay][4]
            if keep: ok = ok and 'files are kept' in L and 'Formatting /data' not in L
            print('PASS' if ok else 'FAIL', f'{time.time()-t0:.1f}s', name, '' if ok else (r, wrote, L)); bad += not ok
        OWN = {'10w': ('1' + W, 'espressowifi', 'p5113'), '10g': ('1' + X, 'espresso3g', 'p5100'), '7w': ('2' + W, 'espressowifi', 'p3110'), '7g': ('2' + X, 'espresso3g', 'p3100')}; L = 'lcd_panel_id='
        for k, (c, dev, old) in OWN.items():
            if only not in ('', k): continue
            run(k + ' 16 GB', k, dev, L + c, 0, lay=1); run(k + ' again keeps /data', k, dev, L + c, 0, lay=1, keep=True, fresh=False)
            run(k + ' 32 GB', k, dev, L + c, 0, data=28450000896, lay=0); run(k + ' smaller 16 GB chip', k, dev, L + c, 0, data=12100000256, lay=3)
            run(k + ' 8 GB', k, dev, L + c, 0, data=5003787264, lay=4); run(k + ' 8 GB again keeps /data', k, dev, L + c, 0, lay=4, keep=True, fresh=False)
            run(k + ' format zip', k, dev, L + c, 0, data=5003787264, lay=4, kind='-format-data'); run(k + ' old TWRP', k, old, L + c, 0, lay=1)
            run(k + ' other panel id', k, dev, L + ('0' if k[0] == '1' else '0x3') + c[1:], 0, lay=1); run(k + ' larger system partition', k, dev, L + c, 0, sysp=1500000000, lay=1)
            run(k + ' sideload', k, dev, L + c, 0, lay=1, side='1')
            whole = open(system, 'rb').read(); sysnow = lambda: open(t + '/by/FACTORYFS', 'rb').read(len(whole))
            def check(what, good):
                nonlocal bad
                print('PASS' if good else 'FAIL', k, what); bad += not good
            check('sideload wrote the whole system', sysnow() == whole)
            # a transfer that breaks at piece 3: same zip with that piece damaged, then the good zip again
            with zipfile.ZipFile(t + '/z.zip') as a, zipfile.ZipFile(t + '/zbroken.zip', 'w', zipfile.ZIP_DEFLATED) as b:
                for n in a.namelist(): b.writestr(n, a.read(n) if n != 'system_2.img' else b'broken')
            def raw(kind, side):
                log = open(t + '/log2', 'w+'); z = f'{t}/z{kind}.zip'
                rc = subprocess.run(sh + [t + '/ub', '3', str(log.fileno()), z], pass_fds=[log.fileno()], stdin=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60, env=dict(os.environ, P5110_TEST_WAIT='0', P5110_TEST_DEV=dev, P5110_TEST_TMP=t, P5110_TEST_BY=t + '/by', P5110_TEST_CMDLINE=t + '/cl', P5110_TEST_SIDE=side)).returncode
                log.seek(0); return rc, log.read()
            def blank():
                for f, n in (('FACTORYFS', 1468006400), ('KERNEL', BP)): open(f'{t}/by/{f}', 'wb').close(); os.truncate(f'{t}/by/{f}', n)
            blank(); rc, l = raw('broken', '1'); two = 2 << 20
            check('broken sideload stops, boot image untouched', rc == 1 and 'stopped at piece 3' in l and 'goes on where it stopped' in l and 'Nothing was changed' not in l and sysnow()[:two] == whole[:two] and not any(sysnow()[two:]) and not any(open(t + '/by/KERNEL', 'rb').read(4096)))
            # pieces 1 and 2 are damaged in this zip: it can only succeed if they are not read again
            with zipfile.ZipFile(t + '/z.zip') as a, zipfile.ZipFile(t + '/zrest.zip', 'w', zipfile.ZIP_DEFLATED) as b:
                for n in a.namelist(): b.writestr(n, a.read(n) if n not in ('system_0.img', 'system_1.img') else b'broken')
            rc, l = raw('rest', '1'); check('second sideload goes on where it stopped', rc == 0 and sysnow() == whole and 'everything verified' in l)
            blank(); rc, l = raw('broken', ''); check('broken zip from a card: refused, nothing written', rc == 1 and 'Nothing was changed' in l and not any(sysnow()))
            run(k + ' 64 GB refused', k, dev, L + c, 1, data=40000000000); run(k + ' tiny data refused', k, dev, L + c, 1, data=3000000000)
            run(k + ' small system refused', k, dev, L + c, 1, sysp=4000000); run(k + ' other boot size refused', k, dev, L + c, 1, bootp=9000000)
        if only in ('', '10w'):
            run('10w P5110 with old TWRP', '10w', 'p5110', L + '1' + W, 0, lay=1)
        if only in ('', 'refuse'):
            for n, dev, c in (('Wi-Fi tablet, 3G TWRP', 'espresso3g', L + '1' + W), ('3G tablet, Wi-Fi TWRP', 'espressowifi', L + '2' + X), ('no carrier, Wi-Fi TWRP', 'espressowifi', L + '1 x=1'), ('7-inch, TWRP p5113', 'p5113', L + '2' + W), ('10-inch, TWRP p3100', 'p3100', L + '1' + X),
                ('P3100, TWRP p3110', 'p3110', L + '2' + X), ('unknown TWRP', 'd2vzw', L + '1' + W), ('TWRP without name', '', L + '1' + W), ('no panel id', 'espressowifi', 'quiet' + W), ('empty id', 'espressowifi', L + W), ('bad id', 'espresso3g', L + 'zz' + X), ('id 1a', 'espressowifi', L + '1a' + W), ('bad hex id', 'espressowifi', L + '0xg' + W)):
                run('refuses ' + n, '', dev, c, 1); run('format zip refuses ' + n, '', dev, c, 1, kind='-format-data')
            for g in ('KERNEL', 'FACTORYFS'): run('refuses other chip, no ' + g, '', 'espressowifi', L + '1' + W, 1, gone=g)
            run('3G without carrier word', '7g', 'espresso3g', L + '2 x=1', 0, lay=1)
    print('SELFTEST FAILED' if bad else 'SELFTEST OK'); return bad

if __name__ == '__main__':
    if sys.argv[1:2] == ['--selftest']: sys.exit(bool(selftest(*sys.argv[2:])))
    if len(sys.argv) != 4: sys.exit(__doc__)
    mk(*sys.argv[1:])
