// SPDX-License-Identifier: GPL-2.0-only
/*
 * Summit SMB136 battery charger, Samsung Galaxy Tab 2 7.0 (GT-P31xx)
 *
 * No datasheet was available. Register values and the enable pin come from
 * Samsung's GPL drivers (drivers/power/smb136_charger.c, Ikkeun Kim, 2011, in
 * the espresso and smdk4412 kernels), the charging policy from their battery
 * manager: stop at 50.0 C or -5.0 C, resume at 42.0 C and 0 C, recharge below
 * 4.15 V, 10 hours at most, 90 minutes for a recharge.
 *
 * Charging is off unless the chip holds the settings and the fuel gauge gives
 * good readings.
 */
#include <linux/delay.h>
#include <linux/err.h>
#include <linux/gpio/consumer.h>
#include <linux/i2c.h>
#include <linux/interrupt.h>
#include <linux/jiffies.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/power_supply.h>
#include <linux/workqueue.h>

#define SMB136_CHARGE_CURRENT	0x00	/* 7:5 fast charge current */
#define SMB136_INPUT_LIMIT	0x01	/* 7:5 input limit in HC mode */
#define SMB136_FLOAT_VOLTAGE	0x02	/* 6:0 3.46 V + n * 10 mV */
#define SMB136_CONTROL_A	0x03
#define SMB136_CONTROL_B	0x04
#define SMB136_PIN_CONTROL	0x05
#define SMB136_OTG_CONTROL	0x06
#define SMB136_SAFETY		0x09
#define SMB136_COMMAND_A	0x31
#define SMB136_STATUS_E		0x36
#define  SMB136_STATUS_E_TERM	BIT(6)	/* current below the termination current */
#define  SMB136_STATUS_E_ERROR	BIT(3)

#define PERIOD_MS		10000
#define HOT_STOP		500		/* 0.1 C */
#define HOT_RESUME		420
#define COLD_STOP		(-50)
#define COLD_RESUME		0
#define OVERVOLT_STOP		4300000		/* uV, our own limit */
#define OVERVOLT_RESUME		4250000
#define RECHARGE_UV		4150000
#define MAX_READ_FAILS		3
#define CHARGE_LIMIT_S		36000
#define RECHARGE_LIMIT_S	5400
#define CABLE_ADC_WALL		1150		/* above: Samsung wall charger */

static bool charging = true;
module_param(charging, bool, 0644);
MODULE_PARM_DESC(charging, "0 = keep the charger off");

struct smb136 {
	struct device		*dev;
	struct i2c_client	*client;
	struct i2c_client	*adc;
	struct power_supply	*gauge;
	struct power_supply	*psy;
	struct gpio_desc	*enable;
	struct gpio_desc	*vbus;
	struct gpio_desc	*usb_sel1, *usb_sel2;
	struct delayed_work	work;
	char			*supplied_to[1];
	unsigned long		started;
	unsigned int		read_fails;
	bool			online;
	bool			wall;
	bool			configured;
	bool			hold;		/* battery guard */
	bool			done;		/* full or time limit, until it needs a recharge */
	bool			recharge;
	bool			on;
};

static void smb136_enable(struct smb136 *smb, bool on)
{
	/* every time, so that nothing else can leave it on */
	gpiod_set_value_cansleep(smb->enable, on);
	if (on == smb->on)
		return;
	smb->on = on;
	if (on)
		smb->started = jiffies;
	dev_info(smb->dev, "charging %s\n", on ? "on" : "off");
}

struct smb136_reg {
	u8 reg, val;
	u8 must;	/* bits that must read back before charging is allowed */
};

/* In Samsung's order. Command A first: bit 7 allows changes of the other registers. */
static int smb136_configure(struct smb136 *smb)
{
	const struct smb136_reg regs[] = {
		{ SMB136_COMMAND_A, smb->wall ? 0x8c : 0x88, 0 },	/* HC mode : USB500 */
		{ SMB136_CHARGE_CURRENT, smb->wall ? 0xd4 : 0x14, 0xe0 }, /* 1.3 A : 0.5 A */
		{ SMB136_PIN_CONTROL, 0x08, 0 },	/* input mode by I2C, not by pin */
		{ SMB136_INPUT_LIMIT, 0x66, 0xe0 },	/* 1.0 A */
		{ SMB136_CONTROL_A, 0x8c, 0 },		/* no automatic recharge */
		{ SMB136_CONTROL_B, 0x28, 0 },
		{ SMB136_OTG_CONTROL, 0x28, 0 },
		{ SMB136_FLOAT_VOLTAGE, 0xca, 0x7f },	/* 4.20 V */
		{ SMB136_SAFETY, 0x4b, 0 },
	};
	int i, ret;

	for (i = 0; i < ARRAY_SIZE(regs); i++) {
		ret = i2c_smbus_write_byte_data(smb->client, regs[i].reg, regs[i].val);
		if (ret < 0)
			return ret;
	}
	for (i = 1; i < ARRAY_SIZE(regs); i++) {
		ret = i2c_smbus_read_byte_data(smb->client, regs[i].reg);
		if (ret < 0)
			return ret;
		if (ret != regs[i].val)
			dev_warn(smb->dev, "register %#x is %#x, wrote %#x\n",
				 regs[i].reg, ret, regs[i].val);
		if ((ret ^ regs[i].val) & regs[i].must)
			return -EIO;
	}
	return 0;
}

/* Current and voltage still ours? The chip loses them with its supply. */
static bool smb136_settings_ok(struct smb136 *smb)
{
	int cur = i2c_smbus_read_byte_data(smb->client, SMB136_CHARGE_CURRENT);
	int volt = i2c_smbus_read_byte_data(smb->client, SMB136_FLOAT_VOLTAGE);

	return cur >= 0 && volt >= 0 && !((cur ^ (smb->wall ? 0xd4 : 0x14)) & 0xe0) &&
	       !((volt ^ 0xca) & 0x7f);
}

/* STMPE811 on another bus, polled, as in the smb347 driver of the 10 inch model */
static int smb136_adc_read(struct i2c_client *adc)
{
	u8 data[2];
	int ret, tries;

	ret = i2c_smbus_write_byte_data(adc, 0x22, BIT(6));	/* capture channel 6 */
	if (ret < 0)
		return ret;
	for (tries = 0; tries < 5; tries++) {
		usleep_range(1000, 1100);
		ret = i2c_smbus_read_byte_data(adc, 0x22);
		if (ret < 0)
			return ret;
		if (ret & BIT(6))
			break;
	}
	if (tries == 5)
		return -ETIMEDOUT;
	ret = i2c_smbus_read_i2c_block_data(adc, 0x3c, 2, data);
	if (ret != 2)
		return -EIO;
	return (data[0] << 8 | data[1]) & 0xfff;
}

/* true only for Samsung's own wall charger; anything unclear is a USB port */
static bool smb136_is_wall_charger(struct smb136 *smb)
{
	static const u8 init[][2] = {
		{ 0x03, 0x02 }, { 0x04, 0x00 }, { 0x0a, 0x00 }, { 0x20, 0x3c },
		{ 0x21, 0x03 }, { 0x17, 0x00 }, { 0x40, 0x00 },
	};
	int i, v = 0, sum = 0, lo = 4096, hi = 0;

	for (i = 0; i < ARRAY_SIZE(init); i++) {
		if (i2c_smbus_write_byte_data(smb->adc, init[i][0], init[i][1]) < 0) {
			dev_warn(smb->dev, "cable ADC not answering, using 0.5 A\n");
			return false;
		}
		if (!i)
			msleep(20);
	}

	msleep(400);
	gpiod_set_value_cansleep(smb->usb_sel1, 0);
	gpiod_set_value_cansleep(smb->usb_sel2, 1);
	msleep(150);
	for (i = 0; i < 5; i++) {
		usleep_range(5000, 5500);
		v = smb136_adc_read(smb->adc);
		if (v < 0)
			break;
		sum += v;
		lo = min(lo, v);
		hi = max(hi, v);
	}
	gpiod_set_value_cansleep(smb->usb_sel1, 1);
	gpiod_set_value_cansleep(smb->usb_sel2, 0);
	if (v < 0) {
		dev_warn(smb->dev, "cable ADC read failed %d, using 0.5 A\n", v);
		return false;
	}
	v = (sum - lo - hi) / 3;
	dev_info(smb->dev, "cable ADC %d: %s\n", v, v > CABLE_ADC_WALL ? "wall charger" : "USB port");
	return v > CABLE_ADC_WALL;
}

/* Returns the battery voltage, or a negative error. Updates the guard. */
static int smb136_guard(struct smb136 *smb)
{
	union power_supply_propval t, v;
	bool hold = smb->hold;
	int ret;

	ret = power_supply_get_property(smb->gauge, POWER_SUPPLY_PROP_TEMP, &t);
	if (!ret)
		ret = power_supply_get_property(smb->gauge, POWER_SUPPLY_PROP_VOLTAGE_NOW, &v);
	if (ret) {
		if (++smb->read_fails >= MAX_READ_FAILS)
			hold = true;
	} else {
		smb->read_fails = 0;
		if (t.intval >= HOT_STOP || t.intval <= COLD_STOP || v.intval > OVERVOLT_STOP)
			hold = true;
		else if (t.intval <= HOT_RESUME && t.intval >= COLD_RESUME &&
			 v.intval <= OVERVOLT_RESUME)
			hold = false;
	}
	if (hold != smb->hold) {
		smb->hold = hold;
		if (ret)
			dev_warn(smb->dev, "no fuel gauge data (%d), charging held off\n", ret);
		else
			dev_info(smb->dev, "battery %d (0.1 C), %d uV: charging %s\n",
				 t.intval, v.intval, hold ? "held off" : "allowed");
	}
	return ret ? ret : v.intval;
}

static void smb136_work(struct work_struct *work)
{
	struct smb136 *smb = container_of(to_delayed_work(work), struct smb136, work);
	bool online = gpiod_get_value_cansleep(smb->vbus) > 0;
	bool changed = online != smb->online, was_on = smb->on, was_done = smb->done;
	int uv, st;

	if (changed) {
		smb136_enable(smb, false);
		smb->online = online;
		smb->configured = false;
		smb->done = false;
		smb->recharge = false;
		dev_info(smb->dev, "supply %s\n", online ? "connected" : "removed");
		if (online)
			smb->wall = smb136_is_wall_charger(smb);
	}

	uv = smb136_guard(smb);

	if (smb->online && smb->configured && !smb136_settings_ok(smb)) {
		dev_warn(smb->dev, "settings lost, applying again\n");
		smb136_enable(smb, false);
		smb->configured = false;
	}
	if (smb->online && !smb->configured) {
		st = smb136_configure(smb);
		if (st)
			dev_err_ratelimited(smb->dev, "chip does not take the settings (%d), not charging\n", st);
		smb->configured = !st;
	}

	if (smb->done && uv >= 0 && uv < RECHARGE_UV) {
		smb->done = false;
		smb->recharge = true;
	}
	if (smb->on && !smb->done) {
		unsigned long limit = smb->recharge ? RECHARGE_LIMIT_S : CHARGE_LIMIT_S;

		st = i2c_smbus_read_byte_data(smb->client, SMB136_STATUS_E);
		if (st >= 0 && (st & SMB136_STATUS_E_ERROR))
			dev_warn_ratelimited(smb->dev, "charger error, status %#x\n", st);
		if (st >= 0 && (st & SMB136_STATUS_E_TERM) && uv >= RECHARGE_UV) {
			dev_info(smb->dev, "battery full, %d uV\n", uv);
			smb->done = true;
		} else if (time_after(jiffies, smb->started + limit * HZ)) {
			dev_warn(smb->dev, "charge time limit, %d uV\n", uv);
			smb->done = true;
		}
	}

	smb136_enable(smb, READ_ONCE(charging) && smb->online && smb->configured &&
			   !smb->hold && !smb->done);

	if (changed || was_on != smb->on || was_done != smb->done)
		power_supply_changed(smb->psy);
	schedule_delayed_work(&smb->work, msecs_to_jiffies(PERIOD_MS));
}

static irqreturn_t smb136_vbus_irq(int irq, void *data)
{
	struct smb136 *smb = data;

	mod_delayed_work(system_wq, &smb->work, msecs_to_jiffies(50));
	return IRQ_HANDLED;
}

static const enum power_supply_property smb136_props[] = {
	POWER_SUPPLY_PROP_STATUS,
	POWER_SUPPLY_PROP_ONLINE,
};

static int smb136_get_property(struct power_supply *psy, enum power_supply_property psp,
			       union power_supply_propval *val)
{
	struct smb136 *smb = power_supply_get_drvdata(psy);

	switch (psp) {
	case POWER_SUPPLY_PROP_ONLINE:
		val->intval = smb->online;
		return 0;
	case POWER_SUPPLY_PROP_STATUS:
		val->intval = !smb->online ? POWER_SUPPLY_STATUS_DISCHARGING :
			      smb->on ? POWER_SUPPLY_STATUS_CHARGING :
			      smb->done ? POWER_SUPPLY_STATUS_FULL :
			      POWER_SUPPLY_STATUS_NOT_CHARGING;
		return 0;
	default:
		return -EINVAL;
	}
}

static const struct power_supply_desc smb136_desc = {
	.name		= "smb136-usb",
	.type		= POWER_SUPPLY_TYPE_USB,
	.properties	= smb136_props,
	.num_properties	= ARRAY_SIZE(smb136_props),
	.get_property	= smb136_get_property,
};

static int smb136_probe(struct i2c_client *client)
{
	struct power_supply_config cfg = { };
	struct device *dev = &client->dev;
	struct i2c_adapter *adap;
	struct device_node *np;
	struct smb136 *smb;
	int i, ret;

	smb = devm_kzalloc(dev, sizeof(*smb), GFP_KERNEL);
	if (!smb)
		return -ENOMEM;
	smb->dev = dev;
	smb->client = client;
	smb->hold = true;	/* until the first good gauge reading */
	i2c_set_clientdata(client, smb);

	/* first of all: off. The pin keeps this level if the probe fails later. */
	smb->enable = devm_gpiod_get(dev, "enable", GPIOD_OUT_LOW);
	if (IS_ERR(smb->enable))
		return dev_err_probe(dev, PTR_ERR(smb->enable), "no enable pin\n");
	smb->vbus = devm_gpiod_get(dev, "vbus-detect", GPIOD_IN);
	if (IS_ERR(smb->vbus))
		return dev_err_probe(dev, PTR_ERR(smb->vbus), "no supply detect pin\n");
	/* USB data lines to the SoC, as the stock kernel leaves them */
	smb->usb_sel1 = devm_gpiod_get(dev, "samsung,usb-sel1", GPIOD_OUT_HIGH);
	if (IS_ERR(smb->usb_sel1))
		return PTR_ERR(smb->usb_sel1);
	smb->usb_sel2 = devm_gpiod_get(dev, "samsung,usb-sel2", GPIOD_OUT_LOW);
	if (IS_ERR(smb->usb_sel2))
		return PTR_ERR(smb->usb_sel2);

	smb->gauge = devm_power_supply_get_by_phandle(dev, "power-supplies");
	if (IS_ERR(smb->gauge))
		return dev_err_probe(dev, PTR_ERR(smb->gauge), "no fuel gauge\n");
	if (!smb->gauge)
		return -EPROBE_DEFER;

	np = of_parse_phandle(dev->of_node, "samsung,cable-adc-bus", 0);
	if (!np)
		return -EINVAL;
	adap = of_find_i2c_adapter_by_node(np);
	of_node_put(np);
	if (!adap)
		return -EPROBE_DEFER;
	smb->adc = devm_i2c_new_dummy_device(dev, adap, 0x41);
	put_device(&adap->dev);
	if (IS_ERR(smb->adc))
		return PTR_ERR(smb->adc);

	ret = i2c_smbus_read_byte_data(client, SMB136_CHARGE_CURRENT);
	if (ret < 0)
		return dev_err_probe(dev, ret, "no SMB136 found\n");
	/* what the bootloader or the chip itself had set, before we write anything */
	for (i = 0; i <= 0x3c; i = i == 0x0b ? 0x31 : i + 1)
		dev_info(dev, "at start: register %#04x = %#04x\n", i,
			 i2c_smbus_read_byte_data(client, i));

	smb->supplied_to[0] = (char *)smb->gauge->desc->name;
	cfg.drv_data = smb;
	cfg.of_node = dev->of_node;
	cfg.supplied_to = smb->supplied_to;
	cfg.num_supplicants = 1;
	smb->psy = devm_power_supply_register(dev, &smb136_desc, &cfg);
	if (IS_ERR(smb->psy))
		return PTR_ERR(smb->psy);

	INIT_DELAYED_WORK(&smb->work, smb136_work);
	ret = gpiod_to_irq(smb->vbus);
	if (ret > 0)
		ret = devm_request_threaded_irq(dev, ret, NULL, smb136_vbus_irq,
						IRQF_TRIGGER_RISING | IRQF_TRIGGER_FALLING |
						IRQF_ONESHOT, "smb136-vbus", smb);
	if (ret < 0)
		dev_warn(dev, "no supply interrupt (%d), polling\n", ret);
	schedule_delayed_work(&smb->work, 0);
	return 0;
}

static void smb136_stop(struct smb136 *smb)
{
	cancel_delayed_work_sync(&smb->work);
	smb136_enable(smb, false);
}

static void smb136_remove(struct i2c_client *client)
{
	struct smb136 *smb = i2c_get_clientdata(client);

	disable_irq(gpiod_to_irq(smb->vbus));
	smb136_stop(smb);
}

/* The guard does not run during suspend, so the charger must not either */
static int smb136_suspend(struct device *dev)
{
	struct smb136 *smb = dev_get_drvdata(dev);

	disable_irq(gpiod_to_irq(smb->vbus));
	smb136_stop(smb);
	return 0;
}

static int smb136_resume(struct device *dev)
{
	struct smb136 *smb = dev_get_drvdata(dev);

	enable_irq(gpiod_to_irq(smb->vbus));
	mod_delayed_work(system_wq, &smb->work, 0);
	return 0;
}

static DEFINE_SIMPLE_DEV_PM_OPS(smb136_pm_ops, smb136_suspend, smb136_resume);

static const struct of_device_id smb136_of_match[] = {
	{ .compatible = "summit,smb136" },
	{ }
};
MODULE_DEVICE_TABLE(of, smb136_of_match);

static struct i2c_driver smb136_driver = {
	.driver = {
		.name		= "smb136",
		.of_match_table	= smb136_of_match,
		.pm		= pm_sleep_ptr(&smb136_pm_ops),
	},
	.probe		= smb136_probe,
	.remove		= smb136_remove,
	.shutdown	= smb136_remove,
};
module_i2c_driver(smb136_driver);

MODULE_DESCRIPTION("Summit SMB136 battery charger");
MODULE_LICENSE("GPL");
