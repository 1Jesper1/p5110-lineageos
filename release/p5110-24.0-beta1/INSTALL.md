# Installing LineageOS 24.0 beta 1 on the Galaxy Tab 2 10.1 Wi-Fi (GT-P5110)

**A first installation on a tablet with the original Samsung software has not been tried yet.** Make a full backup first, and please report how it went: which step, and the text on the screen.

## Read this first
- Only for the **GT-P5110 with 16 GB**. The installer refuses the 7-inch, 3G and 32 GB models. It cannot recognise every other model (GT-P5113 for example): check yours in Settings > About tablet.
- **The first installation erases everything in internal storage**: apps, accounts, photos and files. The data partition is formatted as F2FS. This cannot be undone.
- Updating later from this ROM keeps your apps and files: the installer sees that the format is already right.
- Make sure the battery is at least 50 % charged.

## You need
- **TWRP 3.4.0** on the tablet and a computer with a USB cable
- `lineage-24.0-p5110-beta1.zip`, `lineage-24.0-p5110-beta1-format-data.zip` and `SHA256SUMS`
- An SD card is **not** needed. It is handy for a backup, and for route A
- Recommended: the original Samsung firmware for your model, in case you want to go back

## Before you start
1. Copy your own files from the tablet to a computer, and check the zips against `SHA256SUMS`.
2. Start TWRP: switch the tablet off, unplug the USB cable, hold **Volume Up + Power**.
3. In TWRP: **Backup** > Boot, System and EFS. Copy it to a computer: internal storage is erased later. Keep the EFS backup private.

## Route A: zip on a microSD card
**Install** > choose `lineage-24.0-p5110-beta1.zip` on the card > swipe. It formats /data by itself if needed.

## Route B: no SD card (not tried yet from the original software)
1. Send the small format zip over USB: in TWRP **Advanced > ADB Sideload**, on the computer `adb sideload lineage-24.0-p5110-beta1-format-data.zip`. **This erases internal storage.**
2. **Reboot > Recovery**, so that TWRP sees the new format.
3. Copy `lineage-24.0-p5110-beta1.zip` to internal storage. Large copies over USB can stall: unplug, plug in and copy again.
4. **Install** > choose the zip > swipe.

Do not sideload the big ROM zip: that was slow and failed in our tests.

## Route C: Heimdall, for experts (NOT TESTED)
Unpack `boot.img`, `system.img` and `data.img` from the ROM zip. In download mode (off, then **Volume Down + Power**):

    heimdall flash --KERNEL boot.img --FACTORYFS system.img --DATAFS data.img

**This erases internal storage, and there is no check of the model or of what was written.** Never flash a PIT file or repartition. Leave out `--DATAFS data.img` when you update from this ROM.

## What the installer says
The whole installation took about 10 minutes on our tablet. It can stay on "Checking the zip" or "Writing the system" for several minutes without a sign of life: that is normal, do not interrupt it.
- "/data already has the right format": your files are kept.
- "WARNING: /data will be formatted": internal storage is erased after 20 seconds. To stop, hold the power button now.
- "Nothing was changed": the installer refused; the reason is on the screen.
- "Do not restart": writing failed. Install again or restore your backup.

When it says "Done, everything verified": **Reboot > System**. The start takes about 1.5 minutes, the first time longer.
Root: install the Magisk app (`Magisk-v31.1.apk` in the download).

**Do not use Wipe > Format Data in TWRP.** It makes a format this ROM cannot use. To start clean, use Wipe > swipe to factory reset.

## Going back
Restore your TWRP backup, or flash the original Samsung firmware with a computer. The data partition must then be formatted again, which erases it. Not tried by us.
