# [ROM][UNOFFICIAL][BETA 1] LineageOS 24.0 (Android 17) for Galaxy Tab 2 10.1 Wi-Fi (GT-P5110)

All results come from one GT-P5110 (16 GB), with this zip installed through TWRP.

> **Your warranty is void and you install this at your own risk.** This is a test version. Installing it for the first time **erases all apps, accounts, photos and files** in internal storage.

## What is it?
Android 17 on a 2012 tablet: Linux 6.12 kernel, the original PowerVR SGX540 graphics driver, and video decoding by the tablet's own video chip.

## Works
- Starting up, screen (1280x800), touch, brightness, automatic rotation
- Graphics acceleration
- Wi-Fi
- Bluetooth sound
- Speaker and headphone jack
- Front and rear camera: photo and video (slow, see below), also right after a paused video
- H.264 video by the video chip in the gallery player: 480p and 720p at 30 pictures per second, also upright
- Charging
- Light sensor and motion sensor
- Root (Magisk 31.1 is built in)

## Works partly
| Part | State |
|---|---|
| 720p60 video | plays, but about 42 to 48 of 60 pictures per second are shown (about 19 upright) |
| Upright video | 720p30 about 28 to 29 pictures per second when the tablet is idle, 480p about 25; can drop to about 21 right after rotating |
| Camera | about 10 pictures per second, recordings are slower still |
| GPS | the chip answers and one satellite was seen; no position yet |
| VLC | set Audio output to OpenSL ES if the sound gets stuck |

## Does not work / known problems
- **Built-in speaker silent and no cameras after a first installation:** two settings are missing in beta 1. With USB debugging, type on the computer: `adb root`, then `adb shell setprop persist.vendor.espresso.speaker_mute 0` and `adb shell setprop persist.vendor.p5110.camera 1`. Switch the tablet off and on. Fixed in the next version
- The installer refuses tablets whose data partition has another size than ours, also some with 16 GB. Fixed in the next version
- The battery can show "not charging" or "unknown" while it is charging
- **Microphone: silent on our test tablet, probably a hardware fault** (also silent on older ROMs). The settings are the standard ones. **Please report if it works for you!**
- 1080p video has not been tested properly yet; use 720p or lower
- The tablet does not go into deep sleep, so the battery drains faster with the screen off
- Apps open slowly (1 GB memory, old dual-core processor); lists do not always scroll smoothly
- The start can sometimes hang on the boot animation: hold Power to switch off, then start again
- With the USB cable plugged in while the tablet is off, it goes into charging mode. Unplug it before you start
- "Restart to recovery" may simply start Android: use the buttons
- Copying large files over USB can stall: unplug and plug in again
- No vibration (the tablet has no motor), no Google apps
- **Security:** SELinux is permissive, storage is not encrypted, the build is a userdebug build with public test keys, and USB debugging is open to any computer. Do not keep sensitive data on it

## Not tested
- A first installation on a tablet that still has the original Samsung software. Tested so far: updating a tablet that already had this ROM's data format (files kept), and the formatting step inside TWRP on test partitions
- 32 GB tablets (the installer refuses them), GT-P5100 and GT-P5113 (**not supported**, do not install)
- SD card, USB stick or keyboard, headset microphone and button, compass, infrared, long standby, battery life

## Installing
See INSTALL.md.

## Sources
- Kernel (GPL-2.0): https://github.com/1Jesper1/linux/tree/lineage-24.0-p5110
- Device tree: https://github.com/1Jesper1/android_device_samsung_espressowifi/tree/lineage-24.0-p5110
- Shared device tree: https://github.com/1Jesper1/android_device_samsung_espresso-common/tree/lineage-24.0-p5110
- Patches, build notes and installer: https://github.com/1Jesper1/p5110-lineageos

## Credits
- **LineageOS**, the Android Open Source Project and the Linux kernel developers
- **Andreas Blaesius** and the other espresso maintainers: the original Galaxy Tab 2 device trees
- **Mithil Bavishi**: Galaxy Tab 2 support in the mainline Linux kernel (device trees), which our 6.12 kernel is based on
- **Letux** (H. Nikolaus Schaller): the kernel tree we took the Galaxy Tab 2 support from
- **openpvrsgx** and its contributors: the SGX kernel driver sources for newer kernels
- **rINanDO** and **Dominggoes Isakh**: Galaxy S2 port and memory patches for Android 17
- **Texas Instruments** and **Imagination Technologies**: GPL/MIT kernel driver sources
- **topjohnwu**: Magisk; **TeamWin**: TWRP
- **Claude!** - for LineageOS 24.0
- From the Galaxy Tab 3 Lite (SM-T110) community: **@run4r.ses** and **@jakaco2**; **@notnoelchannel** - for the thread
- **samsung-goya** and **T110-android**: the base trees and kernel sources behind my SM-T210 and SM-T110 ports, which parts of this ROM come from
- My own **lt02wifi (SM-T210)** and **goyawifi (SM-T110)** ports: sensors, video parser, Android patches, reboot fix, app selection
- The closed driver and firmware files belong to Samsung, Texas Instruments, Imagination Technologies and Broadcom; they are only in the ROM zip, not in the sources
