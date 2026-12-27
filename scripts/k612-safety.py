#!/usr/bin/env python3
"""Crash log, watchdog and USB receive fix for a 6.12 P5110 tree. usage: k612-safety.py <kernel tree>  (safe to run twice)"""
import sys, os
os.chdir(sys.argv[1])
def edit(p, pairs, mark):
    s = open(p, encoding='utf-8', errors='surrogateescape', newline='').read()
    if mark in s: print('already done', p); return
    for a, b in pairs:
        assert s.count(a) == 1, (p, s.count(a), a)
        s = s.replace(a, b)
    open(p, 'w', encoding='utf-8', errors='surrogateescape', newline='').write(s); print('changed', p)
edit('arch/arm/boot/dts/ti/omap/omap4-samsung-espresso-common.dtsi', [('''		continuous_splash: framebuffer@bef00000 {''',
'''		/* crash logs, read back in /sys/fs/pstore after a restart; below the bootloader sec_log */
		ramoops@9fc00000 {
			compatible = "ramoops";
			reg = <0x9fc00000 0x100000>;
			record-size = <0x20000>;
			console-size = <0x40000>;
			pmsg-size = <0x40000>;
		};

		continuous_splash: framebuffer@bef00000 {''')], 'ramoops@9fc00000')
G = 'drivers/usb/musb/musb_gadget.c'
edit('drivers/usb/musb/musb_gadget.h', [('''	/* later things are modified based on usage */
''', '''	/* takes a packet that arrived while no request was queued */
	struct work_struct		rx_work;

	/* later things are modified based on usage */
''')], 'rx_work')
edit(G, [('''		txstate(musb, req);
	} else {
		csr = musb_readw(epio, MUSB_RXCSR);
		csr |= MUSB_RXCSR_FLUSHFIFO | MUSB_RXCSR_P_WZC_BITS;
		musb_writew(epio, MUSB_RXCSR, csr);
		musb_writew(epio, MUSB_RXCSR, csr);
''', '''		txstate(musb, req);
	} else {
		/*
		 * A packet may have arrived while the queue was empty. The host
		 * got its ACK, so flushing the FIFO here would lose that data.
		 * Completing the request here could deadlock, because the caller
		 * may hold a lock its completion handler needs: use a work item.
		 */
		csr = musb_readw(epio, MUSB_RXCSR);
		if (csr & MUSB_RXCSR_RXPKTRDY)
			queue_work(system_highpri_wq, &req->ep->rx_work);
'''), ('''/*
 * Context: controller locked, IRQs blocked.
 */
void musb_ep_restart(''', '''static void musb_rx_work(struct work_struct *work)
{
	struct musb_ep *ep = container_of(work, struct musb_ep, rx_work);
	struct musb *musb = ep->musb;
	static atomic_t kept = ATOMIC_INIT(0);
	unsigned long flags;

	if (pm_runtime_resume_and_get(musb->controller) < 0)
		return;
	spin_lock_irqsave(&musb->lock, flags);
	/* does nothing when the endpoint was disabled or the packet was taken meanwhile */
	musb_g_rx(musb, ep->current_epnum);
	spin_unlock_irqrestore(&musb->lock, flags);
	pr_info_ratelimited("musb: kept a waiting packet on rx%d (%d so far)\\n",
			    ep->current_epnum, atomic_inc_return(&kept));
	pm_runtime_mark_last_busy(musb->controller);
	pm_runtime_put_autosuspend(musb->controller);
}

/*
 * Context: controller locked, IRQs blocked.
 */
void musb_ep_restart('''), ('''	INIT_LIST_HEAD(&ep->end_point.ep_list);
''', '''	INIT_LIST_HEAD(&ep->end_point.ep_list);
	INIT_WORK(&ep->rx_work, musb_rx_work);
''')], 'musb_rx_work')
# one boot log line with the speed rating fuse (Samsung id.c: bits 17:16 = 2 -> rated for 1.2 GHz)
edit('arch/arm/mach-omap2/id.c', [("""	pr_info("%s %s\\n", soc_name, soc_rev);
}

void __init omap5xxx_check_revision(void)""", """	pr_info("%s %s\\n", soc_name, soc_rev);
	pr_info("OMAP4 speed fuse 0x%08x\\n", read_tap_reg(0x0218));
}

void __init omap5xxx_check_revision(void)""")], 'OMAP4 speed fuse')
# The only clocksource is the 32 kHz counter, too slow for the kernel's own entropy jitter: boot waited 175 s for "crng init done".
# Use the CPU cycle counter as time stamp inside random.c, as other platforms do.
edit('drivers/char/random.c', [("#define crng_ready() (static_branch_likely(&crng_is_ready) || crng_init >= CRNG_READY)\n", """#define crng_ready() (static_branch_likely(&crng_is_ready) || crng_init >= CRNG_READY)

#ifdef CONFIG_ARCH_OMAP4
static __always_inline unsigned long espresso_cycles(void)
{
	unsigned long v;

	if (!crng_ready()) {	/* switch the counter on, no reset (perf may own it later) */
		asm volatile("mrc p15, 0, %0, c9, c12, 0" : "=r" (v));
		asm volatile("mcr p15, 0, %0, c9, c12, 0" : : "r" (v | 1));
		asm volatile("mcr p15, 0, %0, c9, c12, 1" : : "r" (1UL << 31));
	}
	asm volatile("mrc p15, 0, %0, c9, c13, 0" : "=r" (v));
	return v ^ random_get_entropy_fallback();
}
#undef random_get_entropy
#define random_get_entropy() espresso_cycles()
#endif
""")], 'espresso_cycles')
D='arch/arm/boot/dts/ti/omap/omap4-samsung-espresso10.dts'
# stock PWM: 1600 timer ticks at 38.4 MHz = 41667 ns (24 kHz). Panel link: light off with the screen.
s=open(D).read(); n=s.replace('<&backlight_pwm 0 1600 ','<&backlight_pwm 0 41667 ')
import re
n=re.sub(r'(pwms = <&\w+ 0 )1600( )',r'\g<1>41667\2',n)
if 'backlight = <&backlight>;' not in n:
    a='compatible = "samsung,ltn101al03", "panel-lvds";'; assert n.count(a)==1
    n=n.replace(a,a+'\n\t\tbacklight = <&backlight>;')
if n!=s: open(D,'w').write(n); print('changed',D)
# Panel power: stock switches LCD_EN off with the screen and waits 300 ms (panel-ltn.c). Kept on, the panel can come back grey. Never tested: only with K612_LCD_POWER=1.
if os.environ.get('K612_LCD_POWER') == '1':
    edit('arch/arm/boot/dts/ti/omap/omap4-samsung-espresso-common.dtsi', [("""		regulator-boot-on;
		regulator-always-on;	/* keep the bootloader display powered without a panel driver */
""", """		regulator-boot-on;
		startup-delay-us = <20000>;
		off-on-delay-us = <300000>;
""")], 'off-on-delay-us')
