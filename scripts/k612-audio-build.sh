#!/bin/bash
# Test kernel: alpha2 + WM1811 sound card + GPS UART pads (docs/AUDIO-WORK.md, GPS-WORK.md). Run in WSL.
# Tree ~/p5110/kernel-6.12-audio is a copy of -alpha2. Output ~/p5110/audio-out. The modules in the image are not touched.
R=/mnt/c/Users/USER/Documents/sgx540-open; K=~/p5110/kernel-6.12-audio; O=~/p5110/audio-out
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-; cd $K || exit 1; mkdir -p $O; D=arch/arm/boot/dts/ti/omap
[ -f $O/symvers.alpha2 ] || cp ~/p5110/kernel-6.12-alpha2/Module.symvers $O/symvers.alpha2
cp $R/tools/audio/omap-espresso-wm1811.c sound/soc/ti/
grep -q ESPRESSO_WM1811 sound/soc/ti/Kconfig || python3 - <<'P'
p='sound/soc/ti/Kconfig'; s=open(p).read(); a='config SND_SOC_OMAP_ABE_TWL6040\n'; assert s.count(a)==1
s=s.replace(a,'''config SND_SOC_OMAP_ESPRESSO_WM1811
	tristate "SoC Audio support for the Samsung Galaxy Tab 2 (WM1811)"
	depends on ARCH_OMAP4 && MFD_WM8994 && I2C && GPIOLIB
	select SND_SOC_OMAP_MCBSP
	select SND_SOC_WM8994
	help
	  Sound card of the Samsung Galaxy Tab 2: WM1811 codec on McBSP3.

'''+a); open(p,'w').write(s)
p='sound/soc/ti/Makefile'; s=open(p).read().rstrip('\n')
open(p,'w').write(s+'\nsnd-soc-omap-espresso-wm1811-y := omap-espresso-wm1811.o\nobj-$(CONFIG_SND_SOC_OMAP_ESPRESSO_WM1811) += snd-soc-omap-espresso-wm1811.o\n')
P
grep -q espresso-wm1811 $D/omap4-samsung-espresso10.dts || cat >> $D/omap4-samsung-espresso10.dts <<'T'

/* Sound: WM1811 on I2C1 + McBSP3, pins and clocks from Samsung's 10 inch board files */
/ {
	reg_codec_vbatt: regulator-codec-vbatt {
		compatible = "regulator-fixed";
		regulator-name = "codec-vbatt";
		regulator-always-on;
	};

	codec_osc: clock-codec-osc {
		compatible = "fixed-clock";
		#clock-cells = <0>;
		clock-frequency = <26000000>;
	};

	codec_mclk: clock-codec-gate {
		compatible = "gpio-gate-clock";
		#clock-cells = <0>;
		clocks = <&codec_osc>;
		enable-gpios = <&gpio4 5 GPIO_ACTIVE_HIGH>; /* gpio_101 */
	};

	sound {
		compatible = "samsung,espresso-wm1811";
		pinctrl-names = "default";
		pinctrl-0 = <&codec_pins>;
		ti,mcbsp = <&mcbsp3>;
		audio-codec = <&wm1811>;
		main-mic-bias-gpios = <&gpio2 16 GPIO_ACTIVE_HIGH>; /* gpio_48 */
		ear-mic-bias-gpios = <&gpio2 17 GPIO_ACTIVE_HIGH>; /* gpio_49 */
		ear-gnd-sel-gpios = <&gpio6 11 GPIO_ACTIVE_HIGH>; /* gpio_171 */
	};
};

&omap4_pmx_core {
	mcbsp3_pins: pinmux-mcbsp3-pins {
		pinctrl-single,pins = <
			OMAP4_IOPAD(0x106, PIN_INPUT | MUX_MODE1)	/* abe_pdm_ul_data.abe_mcbsp3_dr */
			OMAP4_IOPAD(0x108, PIN_OUTPUT | MUX_MODE1)	/* abe_pdm_dl_data.abe_mcbsp3_dx */
			OMAP4_IOPAD(0x10a, PIN_INPUT | MUX_MODE1)	/* abe_pdm_frame.abe_mcbsp3_clkx */
			OMAP4_IOPAD(0x10c, PIN_INPUT | MUX_MODE1)	/* abe_pdm_lb_clk.abe_mcbsp3_fsx */
		>;
	};

	codec_ldo_pins: pinmux-codec-ldo-pins {
		pinctrl-single,pins = <
			OMAP4_IOPAD(0x06a, PIN_OUTPUT | MUX_MODE3)	/* gpmc_a21.gpio_45: codec LDO enable */
			OMAP4_IOPAD(0x090, PIN_OUTPUT | MUX_MODE3)	/* gpmc_ncs4.gpio_101: 26 MHz enable */
		>;
	};

	codec_pins: pinmux-codec-pins {
		pinctrl-single,pins = <
			OMAP4_IOPAD(0x070, PIN_OUTPUT | MUX_MODE3)	/* gpmc_a24.gpio_48: main mic bias */
			OMAP4_IOPAD(0x072, PIN_OUTPUT | MUX_MODE3)	/* gpmc_a25.gpio_49: headset mic bias */
			OMAP4_IOPAD(0x17c, PIN_OUTPUT | MUX_MODE3)	/* kpd_col3.gpio_171: headset ground */
		>;
	};

	gps_pins: pinmux-gps-pins {
		pinctrl-single,pins = <
			OMAP4_IOPAD(0x13a, PIN_INPUT_PULLUP | MUX_MODE1)	/* mcspi1_cs1.uart1_rx */
			OMAP4_IOPAD(0x13c, PIN_INPUT_PULLUP | MUX_MODE1)	/* mcspi1_cs2.uart1_cts */
			OMAP4_IOPAD(0x13e, PIN_OUTPUT | MUX_MODE1)	/* mcspi1_cs3.uart1_rts */
			OMAP4_IOPAD(0x140, PIN_OUTPUT | MUX_MODE1)	/* uart3_cts_rctx.uart1_tx */
			OMAP4_IOPAD(0x180, PIN_OUTPUT | MUX_MODE3)	/* kpd_col5.gpio_173: GPS power */
			OMAP4_IOPAD(0x18e, PIN_OUTPUT | MUX_MODE3)	/* kpd_row5.gpio_178: GPS reset */
		>;
	};
};

&mcbsp3 {
	pinctrl-names = "default";
	pinctrl-0 = <&mcbsp3_pins>;
	#sound-dai-cells = <0>;
	status = "okay";
};

&i2c1 {
	wm1811: audio-codec@1a {
		compatible = "wlf,wm1811";
		reg = <0x1a>;
		pinctrl-names = "default";
		pinctrl-0 = <&codec_ldo_pins>;
		#sound-dai-cells = <0>;
		gpio-controller;
		#gpio-cells = <2>;
		clocks = <&codec_mclk>, <&twl 1>;
		clock-names = "MCLK1", "MCLK2";
		wlf,ldo1ena-gpios = <&gpio2 13 GPIO_ACTIVE_HIGH>; /* gpio_45, one line for both LDOs */
		wlf,ldo2ena-gpios = <&gpio2 13 GPIO_ACTIVE_HIGH>;
		wlf,ldoena-always-driven;
		wlf,micbias-cfg = <0x2f 0x29>;
		wlf,gpio-cfg = <0x3 0x0 0x0 0x0 0x0 0x0 0x0 0x8000 0x10000 0x10000 0x10000>;
		AVDD2-supply = <&reg_codec_vbatt>;
		CPVDD-supply = <&reg_codec_vbatt>;
		SPKVDD1-supply = <&reg_codec_vbatt>;
		SPKVDD2-supply = <&reg_codec_vbatt>;
		DBVDD1-supply = <&reg_codec_vbatt>;
		DBVDD2-supply = <&reg_codec_vbatt>;
		DBVDD3-supply = <&reg_codec_vbatt>;
		LDO1VDD-supply = <&reg_codec_vbatt>;
	};
};

/* GPS (Broadcom 47511): plain tty /dev/ttyS0 for the Samsung daemon, power and reset from user space */
&uart1 {
	pinctrl-names = "default";
	pinctrl-0 = <&gps_pins>;
	status = "okay";
};
T
scripts/config -e SOUND -e SND -e SND_SOC -e SND_TIMER -e SND_PCM -d SND_DEBUG -e MFD_WM8994 -e REGULATOR_WM8994 -e GPIO_WM8994 -e SND_SOC_WM8994 -e SND_SOC_OMAP_MCBSP -e SND_SOC_OMAP_ESPRESSO_WM1811
make olddefconfig >/dev/null 2>&1
for o in SND SND_SOC MFD_WM8994 REGULATOR_WM8994 SND_SOC_WM8994 SND_SOC_OMAP_MCBSP SND_SOC_OMAP_ESPRESSO_WM1811 COMMON_CLK; do grep -q "^CONFIG_$o=y" .config || { echo "option $o lost"; exit 1; }; done
nice make -j8 zImage ti/omap/omap4-samsung-espresso10.dtb > $O/build.log 2>&1 || { echo FAILED; grep -nE "error|Error" $O/build.log | head -n 12; exit 1; }
grep -nE "warning|Warning" $O/build.log | grep -iE "espresso|wm8994|mcbsp" | head -n 6
# symbols the ready-made modules (alpha2) use must keep their CRC
awk '{print $2,$1}' $O/symvers.alpha2 | sort > /tmp/a.sym; awk '{print $2,$1}' Module.symvers | sort > /tmp/b.sym
echo "changed symbol CRCs: $(join /tmp/a.sym /tmp/b.sym | awk '$2!=$3' | wc -l)"
bash $R/scripts/mkboot-alpha.sh $K audio1 $O 2>&1 | grep -E "\.img|header|kernel" | cut -c1-150
