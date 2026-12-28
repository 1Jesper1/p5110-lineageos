# Installing LineageOS 24.0 beta 3 on the Galaxy Tab 2

| Model | | State |
|---|---|---|
| **GT-P5110** | 10-inch Wi-Fi | **beta**, tested on one tablet |
| GT-P5113 | 10-inch Wi-Fi (US) | **test only**, never run on a real one |
| GT-P5100 | 10-inch 3G | **test only**, never run on a real one. Works as a Wi-Fi tablet: **no calls, SMS or mobile data** |
| GT-P3110, GT-P3113 | 7-inch Wi-Fi | **test only**, never run on a real one |
| GT-P3100 | 7-inch 3G | **test only**, never run on a real one. Works as a Wi-Fi tablet: **no calls, SMS or mobile data** |

**Not for** the US carrier models (SCH-I705, SCH-I915, SPH-P500, SGH-I497, SGH-T779): most have a different chip.
Not a GT-P5110? **Read "The other models" below before you start.**

## Read this first
- **The first installation erases everything in internal storage**: apps, accounts, photos and files. This cannot be undone. **Updating from beta 1 or 2 keeps them.**
- A first installation on a tablet with the original Samsung software has not been tried yet. Please report how it went: which step, and the text on the screen.
- Charge the battery to at least 50 %. The installer does not check this.

## You need
- The download **unpacked** on a computer. TWRP cannot install the download itself, only the ROM zip inside it
- **TWRP 3.4.0** for your model: "espressowifi" for Wi-Fi models, "espresso3g" for 3G models. The installer refuses if TWRP and tablet do not match
- `lineage-24.0-tab2-beta3.zip` and `SHA256SUMS`
- A microSD card with 2 GB free for a first installation, or a computer with a USB cable
- Recommended: the original Samsung firmware for your model, in case you want to go back

## Before you start
1. Copy your own files from the tablet to a computer, and check the zip against `SHA256SUMS`.
2. Start TWRP: switch the tablet off, unplug the USB cable, hold **Volume Up + Power**.
3. In TWRP: **Backup** > Boot, System and EFS. Copy it to a computer. Keep the EFS backup private.

"Failed to mount /system" in TWRP is normal once this ROM is installed: TWRP cannot read its system format.

## Updating from beta 1 or 2
Copy the zip to internal storage or a microSD card, then in TWRP **Install** > choose the zip > swipe.

## First installation
**With a microSD card:** put the zip on the card, then in TWRP **Install** > choose the zip > swipe. It formats /data by itself.

**Without a card (not tried yet from the original software):**
1. In TWRP **Advanced > ADB Sideload**, on the computer `adb sideload lineage-24.0-tab2-beta3-format-data.zip`. **This erases internal storage.**
2. **Reboot > Recovery**, so that TWRP sees the new format.
3. Copy the ROM zip to internal storage. Large copies over USB can stall: unplug, plug in and copy again.
4. **Install** > choose the zip > swipe.

**By sideload:** TWRP **Advanced > ADB Sideload**, on the computer `adb sideload lineage-24.0-tab2-beta3.zip`. On our tablet this took about 20 minutes. If it stops, **do not start Android: sideload the same zip again**, it goes on where it stopped. A first installation by sideload also formats /data; that has not been tried on a real tablet.

## What the installer says
It took about 10 minutes on our tablet and can be silent for minutes: do not interrupt it.
- "Found: " and your model. **Is it the wrong model? Hold the power button at once** and tell us.
- "/data already has the right format": your files are kept.
- "WARNING: /data will be formatted": internal storage is erased after 20 seconds. To stop, hold the power button now.
- "Nothing was changed": the installer refused; the reason is on the screen.
- "Do not restart": writing failed. Install again or restore your backup.

After "Done, everything verified": **Reboot > System**. The start takes about 1.5 minutes, the first time longer. No picture after 10 minutes: hold the power button to switch off, go back to TWRP and restore your backup.
Root: install the Magisk app (`Magisk-v31.1.apk` in the download).

**Do not use Wipe > Format Data in TWRP.** It makes a format this ROM cannot use. To start clean, use Wipe > swipe to factory reset.

## Going back
Restore your TWRP backup, or flash the original Samsung firmware with a computer. The data partition must then be formatted again, which erases it. Not tried by us.

## The other models: test only
**This ROM has never run on a real GT-P5113, P5100, P3110, P3113 or P3100.** Those parts were made from Samsung's source code and checked only on a PC. It may not start, or parts may not work. Only for testers who can restore their tablet.

### Charging: watch it the first time
The charger control is new for all models except the GT-P5110. Put the tablet on a hard surface that cannot burn, and **stay with it. Do not charge it overnight or alone.** Unplug it if it gets hot, swells or smells.

7-inch models: to keep charging off, `adb shell su -c 'echo 0 > /sys/module/smb136_charger/parameters/charging'` (until the next restart, needs Magisk).

### Please send us
- Your model, the "Found:" line, and `adb shell cat /proc/cmdline` without the serial number.
- After 5 minutes on the charger, with Magisk installed and USB debugging on: `adb shell su -c dmesg > dmesg.txt` and `adb shell dumpsys battery > battery.txt`. Remove serial numbers and Wi-Fi names before you post them. We look for "smb136" (7-inch), "cable ADC" and "charge guard" (10-inch).
- What works: picture, touch in all corners, rotation, Wi-Fi, sound, camera, charging.

### Known
- P5113: a headset may be seen as headphones without a microphone. The infrared transmitter does not work (also P3113).
- P5100 and P3100: the modem is kept off, the SIM card is not used. No vibration.
- 7-inch models: no automatic brightness, the battery percentage may be wrong. Chargers from other brands charge slowly (0.5 A).
- Settings shows GT-P5110 on every model: the system is shared.
