#!/usr/bin/env python3
"""P5110 debug: number the boot path. p5110_step(N) draws N as 10 big blocks in the bootloader
framebuffer (white=1, black=0, MSB left), overwritten each time. Run in the kernel tree root.
Writes the id -> source line table to argv[1]."""
import re
import sys

STEP_C = '''/* P5110 debug: show the last boot step reached as 10 bits (needs the fb identity map). */
void p5110_step(int id)
{
	int b, x, y;
	for (b = 0; b < 10; b++) {
		u32 c = (id >> (9 - b)) & 1 ? 0x00ffffff : 0x00000000;
		volatile u32 *fb = (volatile u32 *)(0xbef00000 + 5120 * 420 + b * 320);
		for (y = 0; y < 64; y++)
			for (x = 0; x < 60; x++)
				fb[y * 1280 + x] = c;
	}
}

'''
DECL = 'void p5110_step(int id);\n'
CALL = re.compile(r'^\t[A-Za-z_][A-Za-z_0-9]*\(.*\);\n$')
SKIP = ('p5110_', 'panic(', 'BUG', 'return', 'WARN', 'pr_', 'early_print')
table = []


def read(p):
    return open(p).read()


def span(s, head):
    i = s.index(head)
    return i, s.index('\n}\n', i) + 3


def number(body, path, after=None):
    """Insert a step after every one-tab call statement; optionally only after `after`."""
    out, active = [], after is None
    for line in body.splitlines(True):
        out.append(line)
        if active and CALL.match(line) and not line.strip().startswith(SKIP):
            table.append('%d\t%s\tafter %s' % (len(table) + 1, path, line.strip()))
            out.append('\tp5110_step(%d);\n' % len(table))
        if after and after in line:
            active = True
    return ''.join(out)


def mark(path, label):
    table.append('%d\t%s\t%s' % (len(table) + 1, path, label))
    return '\tp5110_step(%d);\n' % len(table)


setup = read('arch/arm/kernel/setup.c')
mmu = read('arch/arm/mm/mmu.c')
main = read('init/main.c')
assert 'p5110_step' not in setup + mmu + main

# drop the old per-stage marks that the step display replaces
mmu = re.sub(r'\tp5110_idmark\(\d+, 0x[0-9a-f]+\);\n', '', mmu)
main = re.sub(r'\tp5110_fbmark\(\d+, 0x[0-9a-f]+\);[^\n]*\n', '', main)

# setup_arch: from arm_memblock_init up to and including the line before paging_init
a, b = span(setup, 'void __init setup_arch(char **cmdline_p)')
body = setup[a:b]
cut = body.index('\tpaging_init(mdesc);\n')
pre = number(body[:cut], 'setup_arch', after='arm_memblock_init(mdesc);')
pre += mark('setup_arch', 'calling paging_init')

# paging_init and the page table clearing
table_mid = len(table)
i = mmu.index('Clear out all the mappings below the kernel image')
i = mmu.rindex('\t/*', 0, i)
mmu = mmu[:i] + mark('prepare_page_table', 'entered') + mmu[i:]
j = mmu.index('\t/*', mmu.index('for ( ; addr < PAGE_OFFSET', i))
mmu = mmu[:j] + mark('prepare_page_table', 'low mappings cleared') + mmu[j:]
a2, b2 = span(mmu, 'void __init paging_init(const struct machine_desc *mdesc)')
pb = mmu[a2:b2]
pb = pb.replace('\tprepare_page_table();\n', mark('paging_init', 'before prepare_page_table') + '\tprepare_page_table();\n')
pb = number(pb, 'paging_init')
mmu = mmu[:a2] + pb + mmu[b2:]
k = mmu.index('static inline void')  if False else mmu.index('\nstatic ')
mmu = mmu[:k] + '\n' + DECL + mmu[k:]

# rest of setup_arch
post = number(body[cut:], 'setup_arch')
setup = setup[:a] + pre + post + setup[b:]
k = setup.index('/* P5110 debug: marker through the early identity map')
setup = setup[:k] + STEP_C + setup[k:]

# start_kernel after setup_arch, then kernel_init
a, b = span(main, 'start_kernel(void)\n{')
main = main[:a] + number(main[a:b], 'start_kernel', after='setup_arch(&command_line);') + main[b:]
a, b = span(main, 'static int __ref kernel_init(void *unused)')
main = main[:a] + number(main[a:b], 'kernel_init') + main[b:]
k = main.index('\nstatic ')
main = main[:k] + '\n' + DECL + main[k:]

open('arch/arm/kernel/setup.c', 'w').write(setup)
open('arch/arm/mm/mmu.c', 'w').write(mmu)
open('init/main.c', 'w').write(main)
open(sys.argv[1], 'w').write('\n'.join(table) + '\n')
print('steps:', len(table))
