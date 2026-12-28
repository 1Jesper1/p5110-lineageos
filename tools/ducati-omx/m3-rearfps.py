#!/usr/bin/env python3
"""m3-rearfps.py IN.elf OUT.elf MAX MIN: changes the rear sensor's fps_auto table in the user's own M3 firmware file (frame times in 0.1 ms; Samsung: auto 1000 334, 15 fps 666 666, 30 fps 334 334). Only two 16-bit values change. Contains no firmware."""
import struct, sys
d = bytearray(open(sys.argv[1], 'rb').read()); mx, mn = int(sys.argv[3]), int(sys.argv[4])
assert 333 <= mn <= mx <= 1000, 'outside what Samsung uses'
t = lambda a, b: struct.pack('<III', 0x002A025A, 0x0F120000 | a, 0x0F120000 | b)
page = struct.pack('<II', 0xFCFCD000, 0x00287000)          # fps_auto is the one directly followed by the next table
hit = [i for i in range(0, len(d) - 32, 4) if d[i:i + 12] == t(1000, 334) and d[i + 12:i + 20] == page]
assert len(hit) == 1, hit
d[hit[0]:hit[0] + 12] = t(mx, mn); open(sys.argv[2], 'wb').write(d); print('table at', hex(hit[0]), '->', mx, mn)
