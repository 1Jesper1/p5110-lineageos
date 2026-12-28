/* The few kernel interfaces smb136-charger.c uses, simulated */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>
#include <errno.h>
#define EPROBE_DEFER 517
typedef uint8_t u8;
#define BIT(n) (1U << (n))
#define ARRAY_SIZE(a) ((int)(sizeof(a) / sizeof((a)[0])))
#define min(a, b) ((a) < (b) ? (a) : (b))
#define max(a, b) ((a) > (b) ? (a) : (b))
#define READ_ONCE(x) (x)
#define container_of(p, t, m) ((t *)((char *)(p) - offsetof(t, m)))
#define HZ 100
#define GFP_KERNEL 0
#define module_param(a, b, c)
#define MODULE_PARM_DESC(a, b)
#define MODULE_DEVICE_TABLE(a, b)
#define MODULE_DESCRIPTION(a)
#define MODULE_LICENSE(a)
#define module_i2c_driver(d) struct i2c_driver *fake_drv = &d
#define pm_sleep_ptr(p) (p)
#define DEFINE_SIMPLE_DEV_PM_OPS(n, s, r) const struct dev_pm_ops n = { s, r }
#define IS_ERR(p) ((intptr_t)(p) < 0 && (intptr_t)(p) > -4096)
#define PTR_ERR(p) ((int)(intptr_t)(p))
#define time_after(a, b) ((long)((b) - (a)) < 0)
#define msecs_to_jiffies(m) ((m) / 10)
static unsigned long jiffies;
struct device_node { int x; };
struct device { struct device_node *of_node; void *drvdata; };
struct dev_pm_ops { int (*s)(struct device *); int (*r)(struct device *); };
#define dev_info(d, ...) do { if (getenv("V")) printf("   " __VA_ARGS__); } while (0)
#define dev_warn dev_info
#define dev_err_ratelimited dev_info
#define dev_warn_ratelimited dev_info
#define dev_err_probe(d, r, ...) (r)
static void *devm_kzalloc(struct device *d, size_t s, int f) { return calloc(1, s); }
static void *dev_get_drvdata(struct device *d) { return d->drvdata; }
static void msleep(int m) {} static void usleep_range(int a, int b) {}
struct work_struct { int x; }; struct delayed_work { struct work_struct work; };
#define to_delayed_work(w) container_of(w, struct delayed_work, work)
#define INIT_DELAYED_WORK(w, f) ((void)(f))
static int system_wq;
#define mod_delayed_work(q, w, t) ((void)(q))
#define schedule_delayed_work(w, t) ((void)0)
#define cancel_delayed_work_sync(w) ((void)0)
/* pins, logical values */
struct gpio_desc { int val; };
static struct gpio_desc pin_enable, pin_vbus, pin_sel1, pin_sel2;
enum { GPIOD_IN, GPIOD_OUT_LOW, GPIOD_OUT_HIGH };
static struct gpio_desc *devm_gpiod_get(struct device *d, const char *n, int f)
{
	struct gpio_desc *g = !strcmp(n, "enable") ? &pin_enable : !strcmp(n, "vbus-detect") ? &pin_vbus : strstr(n, "sel1") ? &pin_sel1 : &pin_sel2;
	if (f != GPIOD_IN) g->val = f == GPIOD_OUT_HIGH;
	return g;
}
static void gpiod_set_value_cansleep(struct gpio_desc *g, int v) { g->val = v; }
static int gpiod_get_value_cansleep(struct gpio_desc *g) { return g->val; }
static int gpiod_to_irq(struct gpio_desc *g) { return 5; }
typedef int irqreturn_t; enum { IRQ_HANDLED = 1 };
#define IRQF_TRIGGER_RISING 1
#define IRQF_TRIGGER_FALLING 2
#define IRQF_ONESHOT 4
#define devm_request_threaded_irq(...) (0)
#define disable_irq(i) ((void)0)
#define enable_irq(i) ((void)0)
/* I2C: 0x4d = charger, 0x41 = cable ADC */
struct i2c_adapter { struct device dev; };
struct i2c_client { struct device dev; int addr; };
struct of_device_id { const char *compatible; };
struct i2c_driver { struct { const char *name; const struct of_device_id *of_match_table; const struct dev_pm_ops *pm; } driver; int (*probe)(struct i2c_client *); void (*remove)(struct i2c_client *); void (*shutdown)(struct i2c_client *); };
static struct device_node node; static struct i2c_adapter adapter;
static struct i2c_client chip_client = { { &node }, 0x4d }, adc_client = { { &node }, 0x41 };
static u8 chip[256]; static int chip_present = 1, adc_present = 1, adc_value, stuck_reg = -1, writes;
static void i2c_set_clientdata(struct i2c_client *c, void *p) { c->dev.drvdata = p; }
static void *i2c_get_clientdata(struct i2c_client *c) { return c->dev.drvdata; }
static int i2c_smbus_write_byte_data(struct i2c_client *c, u8 r, u8 v)
{
	if (c->addr == 0x41) return adc_present ? 0 : -ENXIO;
	if (!chip_present) return -ENXIO;
	writes++; if (r != stuck_reg) chip[r] = v; return 0;
}
static int i2c_smbus_read_byte_data(struct i2c_client *c, u8 r)
{
	if (c->addr == 0x41) return adc_present ? 0x40 : -ENXIO;
	return chip_present ? chip[r] : -ENXIO;
}
static int i2c_smbus_read_i2c_block_data(struct i2c_client *c, u8 r, u8 n, u8 *d) { d[0] = adc_value >> 8; d[1] = adc_value; return n; }
static struct device_node *of_parse_phandle(struct device_node *n, const char *s, int i) { return n; }
static struct i2c_adapter *of_find_i2c_adapter_by_node(struct device_node *n) { return &adapter; }
#define of_node_put(n) ((void)0)
#define put_device(d) ((void)0)
static struct i2c_client *devm_i2c_new_dummy_device(struct device *d, struct i2c_adapter *a, int addr) { return &adc_client; }
/* power supply class */
enum power_supply_property { POWER_SUPPLY_PROP_STATUS, POWER_SUPPLY_PROP_ONLINE, POWER_SUPPLY_PROP_TEMP, POWER_SUPPLY_PROP_VOLTAGE_NOW };
enum { POWER_SUPPLY_STATUS_CHARGING = 1, POWER_SUPPLY_STATUS_DISCHARGING, POWER_SUPPLY_STATUS_NOT_CHARGING, POWER_SUPPLY_STATUS_FULL };
enum { POWER_SUPPLY_TYPE_USB };
union power_supply_propval { int intval; };
struct power_supply;
struct power_supply_desc { const char *name; int type; const enum power_supply_property *properties; int num_properties; int (*get_property)(struct power_supply *, enum power_supply_property, union power_supply_propval *); };
struct power_supply_config { void *drv_data; struct device_node *of_node; char **supplied_to; int num_supplicants; };
struct power_supply { const struct power_supply_desc *desc; void *drv; };
static struct power_supply_desc gd = { "max170xx_battery" }; static struct power_supply gauge = { &gd }, psy_;
static int gauge_present = 1, gauge_err, bat_temp, bat_uv;
static struct power_supply *devm_power_supply_get_by_phandle(struct device *d, const char *p) { return gauge_present ? &gauge : NULL; }
static struct power_supply *devm_power_supply_register(struct device *d, const struct power_supply_desc *e, const struct power_supply_config *c) { psy_.desc = e; psy_.drv = c->drv_data; return &psy_; }
static void *power_supply_get_drvdata(struct power_supply *p) { return p->drv; }
static void power_supply_changed(struct power_supply *p) {}
static int power_supply_get_property(struct power_supply *p, enum power_supply_property q, union power_supply_propval *v) { if (gauge_err) return gauge_err; v->intval = q == POWER_SUPPLY_PROP_TEMP ? bat_temp : bat_uv; return 0; }
