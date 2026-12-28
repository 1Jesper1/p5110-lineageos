/* Host test of smb136-charger.c against a simulated chip, gauge, cable ADC and pins. Build and run: tools/smb136/test.sh */
#include "fake.h"
#include "smb136-charger.c"

static int bad, n;
#define CHECK(name, c) do { int ok_ = !!(c); n++; bad += !ok_; printf("%s %s\n", ok_ ? "PASS" : "FAIL", name); } while (0)
static struct smb136 *S;
#define EN (pin_enable.val)			/* logical: 1 = charging */
static void tick(int s) { jiffies += s * HZ; smb136_work(&S->work.work); }
static void plug(int on, int adc) { pin_vbus.val = on; adc_value = adc; tick(1); }

int main(void)
{
	struct i2c_client *c = &chip_client; int i, r;

	jiffies = 1000; bat_temp = 250; bat_uv = 3800000; pin_enable.val = 1;
	/* probe problems: always off */
	chip_present = 0; r = smb136_probe(c); CHECK("no chip: probe fails, charger off", r < 0 && !EN);
	chip_present = 1; gauge_present = 0; pin_enable.val = 1; r = smb136_probe(c); CHECK("no gauge yet: deferred, charger off", r == -EPROBE_DEFER && !EN); gauge_present = 1;
	memset(chip, 0, sizeof chip); chip[2] = 0xff; writes = 0;
	r = smb136_probe(c); S = i2c_get_clientdata(c); CHECK("probe ok, off, wrote nothing", !r && !EN && !writes);
	tick(0); CHECK("no cable: off", !EN && !writes);

	plug(1, 800); CHECK("PC port: 0.5 A, 4.20 V, on", EN && chip[0] == 0x14 && chip[0x31] == 0x88 && chip[2] == 0xca && chip[1] == 0x66);
	CHECK("USB switch back to the SoC", pin_sel1.val == 1 && pin_sel2.val == 0);
	plug(0, 0); CHECK("unplugged: off", !EN);
	plug(1, 2000); CHECK("wall charger: 1.3 A, HC mode, on", EN && chip[0] == 0xd4 && chip[0x31] == 0x8c);

	bat_temp = 499; tick(10); CHECK("49.9 C: on", EN);
	bat_temp = 500; tick(10); CHECK("50.0 C: off", !EN);
	bat_temp = 421; tick(10); CHECK("42.1 C: still off", !EN);
	bat_temp = 420; tick(10); CHECK("42.0 C: on again", EN);
	bat_temp = -50; tick(10); CHECK("-5.0 C: off", !EN);
	bat_temp = -1; tick(10); CHECK("-0.1 C: still off", !EN);
	bat_temp = 0; tick(10); CHECK("0 C: on again", EN);
	bat_temp = 250; bat_uv = 4300001; tick(10); CHECK("over voltage: off", !EN);
	bat_uv = 4260000; tick(10); CHECK("4.26 V: still off", !EN);
	bat_uv = 3900000; tick(10); CHECK("voltage fine: on", EN);

	gauge_err = -5; tick(10); tick(10); CHECK("2 failed gauge reads: still on", EN);
	tick(10); CHECK("3 failed gauge reads: off", !EN);
	plug(0, 0); plug(1, 800); CHECK("replug without gauge: off", !EN);
	gauge_err = 0; tick(10); CHECK("gauge back: on", EN);

	chip[0x36] = 0x40; tick(10); CHECK("end bit at 3.9 V is ignored", EN);
	bat_uv = 4190000; tick(10); CHECK("full at 4.19 V: off", !EN && S->done);
	{ union power_supply_propval v; smb136_get_property(S->psy, POWER_SUPPLY_PROP_STATUS, &v); CHECK("reports full", v.intval == POWER_SUPPLY_STATUS_FULL); }
	chip[0x36] = 0; bat_uv = 4150000; tick(10); CHECK("4.15 V: not yet again", !EN);
	bat_uv = 4149000; tick(10); CHECK("below 4.15 V: recharge", EN);
	bat_uv = 4180000; for (i = 0; i < 539; i++) tick(10); CHECK("recharge 89 min: on", EN);
	tick(10); tick(10); CHECK("recharge over 90 min: off", !EN);
	plug(0, 0); bat_uv = 3700000; plug(1, 2000); bat_uv = 4180000; for (i = 0; i < 3599; i++) tick(10); CHECK("charge just under 10 h: on", EN);
	tick(10); tick(10); CHECK("charge over 10 h: off", !EN);

	plug(0, 0); bat_uv = 3700000; plug(1, 2000); chip[0] = 0xf4; tick(10); CHECK("chip reset current: set again", EN && chip[0] == 0xd4);
	chip[2] = 0xff; stuck_reg = 2; tick(10); CHECK("float voltage does not stick: off", !EN); tick(10); CHECK("and stays off", !EN);
	stuck_reg = -1; tick(10); CHECK("chip works again: on", EN && chip[2] == 0xca);
	stuck_reg = 0; plug(0, 0); chip[0] = 0xf4; plug(1, 800); CHECK("current does not stick on a PC: off", !EN); stuck_reg = -1; tick(10);
	chip_present = 0; tick(10); CHECK("chip stops answering: off", !EN); chip_present = 1; tick(10); CHECK("answers again: on", EN);
	adc_present = 0; plug(0, 0); plug(1, 2000); CHECK("no cable ADC: 0.5 A", EN && chip[0] == 0x14); adc_present = 1;
	charging = false; tick(10); CHECK("charging=0: off", !EN); charging = true; tick(10); CHECK("charging=1: on", EN);
	smb136_suspend(&c->dev); CHECK("suspend: off", !EN); smb136_resume(&c->dev); tick(1); CHECK("resume: on", EN);
	smb136_remove(c); CHECK("shutdown: off", !EN);
	printf("%d checks, %d failed\n%s\n", n, bad, bad ? "SMB136 TEST FAILED" : "SMB136 TEST OK");
	return !!bad;
}
