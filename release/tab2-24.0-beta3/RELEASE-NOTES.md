# [ROM][UNOFFICIAL][BETA 3] LineageOS 24.0 (Android 17) for Galaxy Tab 2 10.1 Wi-Fi (GT-P5110)

One zip for the whole Galaxy Tab 2 family, but **only the GT-P5110 is a beta.** All results below come from one GT-P5110 (16 GB) that runs the same system and boot image as in this zip.

**GT-P5113, GT-P5100, GT-P3110, GT-P3113 and GT-P3100 are test only:** this ROM has never run on a real tablet of these models. Read "The other models" in INSTALL.md first, above all about charging.

> **Your warranty is void and you install this at your own risk.** This is a test version. Installing it for the first time **erases all apps, accounts, photos and files** in internal storage. Updating from beta 1 or 2 keeps them.

## New in beta 3
- **1080p video** plays in the gallery at about 30 pictures per second. The first 6 to 12 seconds stutter (about 10 to 25), because the app and the video start at the same time. 1080p60 clips play with every second picture left out: this chip cannot do more
- **720p60 video** is much smoother: the gallery now hides the player's buttons by itself while playing, and those cost most of the speed
- **Rear camera** faster: about 15 pictures per second indoors instead of 10. The picture is a little darker
- **Recording:** sound and picture stay together better; recordings are still slow (about 8 pictures per second)
- **Screen:** no more flash of wrong colours when the tablet wakes up
- **Internal storage** runs in a faster mode (DDR52)
- **Launcher:** fixed a crash after locking and unlocking or changing the theme
- **Blur effects**, for those who like them: Settings > Accessibility > Color & motion > turn "Reduce blur effects" off. It makes the notification shade clearly slower
- **GT-P3110: the second microphone is now set up. Not tested, please report!**
- **Boot logo:** LineageOS logo with "Galaxy Tab 2" while the kernel starts
- **Installer:** sideloading works now, about 20 minutes. If it breaks, start it again: it goes on where it stopped (tested on our tablet)

## What is it?
Android 17 on a 2012 tablet: Linux 6.12 kernel, the original PowerVR SGX540 graphics driver, and video decoding by the tablet's own video chip.

## Works (GT-P5110)
- Starting up, screen (1280x800), touch, brightness, automatic rotation
- Graphics acceleration
- Wi-Fi, Bluetooth sound
- Speaker and headphone jack
- Front and rear camera: photo and video (slow, see below)
- H.264 video by the video chip in the gallery player: 240p, 360p, 480p and 720p
- Charging
- Light sensor and motion sensor
- Root (Magisk 31.1 is built in)

## Works partly
| Part | State |
|---|---|
| 720p60 video | about 50 to 60 pictures per second; about 35 to 42 while the player's buttons are on the screen |
| 1080p video | 1080p30 and 1080p60: about 30 pictures per second, after a slow start of 6 to 12 seconds. Longer just after starting the tablet |
| Upright video | 720p30 about 28 to 29 pictures per second when the tablet is idle, 480p about 25 (measured on beta 1) |
| Camera | rear: about 15 pictures per second indoors, front: 10 or more, depending on the light. Recordings: about 8 |
| Charging from a computer | a USB port gives little power: the battery only fills while the tablet is idle, and drains slowly in use. Use the wall charger |
| GPS | the chip answers and one satellite was seen; no position yet |
| VLC | set Audio output to OpenSL ES if the sound gets stuck |

## Does not work / known problems
- **Microphone: silent on our test tablet, probably a hardware fault** (also silent on older ROMs). **Please report if it works for you!**
- The tablet does not go into deep sleep, so the battery drains faster with the screen off
- One user saw 3D graphics stop in the browser (WebGL) in 2 of 5 runs. We could not reproduce it. If it happens to you, please send the web page and a log
- The boot animation is slow and jerky
- Apps open slowly (1 GB memory, old dual-core processor); lists do not always scroll smoothly
- The start can sometimes hang on the boot animation: hold Power to switch off, then start again
- With the USB cable plugged in while the tablet is off, it goes into charging mode. Unplug it before you start
- Copying large files over USB can stall: unplug and plug in again
- No vibration (the tablet has no motor), no Google apps
- **Security:** SELinux is permissive, storage is not encrypted, the build is a userdebug build with public test keys, and USB debugging is open to any computer. Do not keep sensitive data on it

## Not tested
- A first installation on a tablet that still has the original Samsung software. Tested: updating with the files kept (beta 3 by sideload), and the formatting step inside TWRP on test partitions
- YouTube, long films, long recordings, the cameras in bright sun and in the dark
- Any model other than the GT-P5110, and tablets with 8 or 32 GB
- SD card, USB stick or keyboard, headset microphone and button, compass, infrared, long standby, battery life

## Installing
**Unpack the download first.** Install or sideload only the ROM zip inside, `lineage-24.0-tab2-beta3.zip`, not the download itself. Then see INSTALL.md.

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
- The closed driver and firmware files belong to Samsung, Texas Instruments, Imagination Technologies and Broadcom; they are only in the ROM zip, not in the sources. The camera and video processor firmware (`ducati-m3.elf`, Samsung and Texas Instruments) is **modified**: another file format and a larger video memory area (since beta 2), and a shorter longest exposure of the rear camera (66.6 instead of 100 ms, since beta 3)
