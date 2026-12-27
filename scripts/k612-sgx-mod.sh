#!/usr/bin/env bash
# Rebuild pvrsrvkm for the flashed test11 kernel (run inside WSL via scripts/wsl.sh). Swaps .config, restores it after.
set -u
K=$HOME/p5110/kernel-6.12; E=$HOME/p5110/k612-sgx/drivers/gpu/drm/pvrsgx/1.14.3699939/eurasia_km
LOG=$HOME/p5110/sgx-mod.log; : > "$LOG"
grep -q '^ccflags-y += -DSUPPORT_MEMINFO_IDS' "$E/Makefile" || sed -i 's/^ccflags-y += -DSUPPORT_ACTIVE_POWER_MANAGEMENT$/&\n# stock userspace layout has ui64Stamp in PVRSRV_CLIENT_MEM_INFO\nccflags-y += -DSUPPORT_MEMINFO_IDS/' "$E/Makefile"
# dc_nohw: dummy display class (stock WSEGL/gralloc need one); source from the sibling 3759903 tree
if [ ! -d "$E/services4/3rdparty/dc_nohw" ]; then cp -r "$E/../../1.14.3759903/eurasia_km/services4/3rdparty/dc_nohw" "$E/services4/3rdparty/"; fi
grep -q '^obj-m += dc_nohw.o' "$E/Makefile" || cat >> "$E/Makefile" <<'M'
obj-m += dc_nohw.o
dc_nohw-y := services4/3rdparty/dc_nohw/dc_nohw_displayclass.o services4/3rdparty/dc_nohw/dc_nohw_linux.o
ccflags-y += -DDC_NOHW_BUFFER_WIDTH=1280 -DDC_NOHW_BUFFER_HEIGHT=800 -DDISPLAY_CONTROLLER=dc_nohw -DDC_NOHW_DISCONTIG_BUFFERS
# DISCONTIG: the contiguous path calls dma_alloc_coherent(NULL), an oops on 6.12
# with SUPPORT_DRI_DRM dc_nohw gets no module_init and never registers
CFLAGS_services4/3rdparty/dc_nohw/dc_nohw_linux.o += -USUPPORT_DRI_DRM
CFLAGS_services4/3rdparty/dc_nohw/dc_nohw_displayclass.o += -USUPPORT_DRI_DRM
M
# 6.12 __vmalloc takes two arguments
sed -i 's/, *pgprot_noncached(PAGE_KERNEL))/)/' "$E/services4/3rdparty/dc_nohw/dc_nohw_linux.c"
# the JTable export is disabled in this tree; dc_nohw needs it
sed -i 's|^#ifdef ODD\t// leads to "exported twice".*$|#if 1 /* export for dc_nohw */|' "$E/services4/srvkm/env/linux/module.c"
# stock userspace sends the ION map request on the DMABUF command numbers
python3 "$(dirname "$0")/sgx-ion-km.py" "$E" || exit 1
# GPU fences: dma_fence/sync_file port of pvr_sync (tools/pvr-sync)
R=$(cd "$(dirname "$0")/.." && pwd)
bash "$R/tools/pvr-sync/assemble.sh" >>"$LOG" 2>&1 && python3 "$R/tools/pvr-sync/apply.py" "$E" || exit 1
# whole-cache ops: stock code loops forever / races the PL310 (docs/FREEZE-ABORT-IDEAS.md)
python3 "$R/tools/pvr-cache/apply.py" "$E" || exit 1
cp "$K/.config" "$LOG.config-saved"
cp "$HOME/p5110/config-test11-sgx" "$K/.config"
A="ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-"
make -C "$K" $A -j"$(nproc)" modules_prepare >>"$LOG" 2>&1
make -C "$K" $A -j"$(nproc)" M="$E" SOC=omap4 SGX=sgx540 SGX_REV=120 AM_VERSION=4 TARGET_TYPE=m SOC_VENDOR=ti SOC_FAMILY=omap SGX_FLAG=SGX540 modules >>"$LOG" 2>&1; rc=$?
cp "$LOG.config-saved" "$K/.config"; make -C "$K" $A modules_prepare >>"$LOG" 2>&1
echo build_rc=$rc; grep -m8 -i 'error\|undefined!' "$LOG" | cut -c1-200
ko=$(find "$E" -name 'pvrsrvkm*.ko' -newer "$LOG.config-saved" | head -1); [ -n "$ko" ] && cp "$ko" "$HOME/p5110/pvrsrvkm-ids.ko" && ls -l "$HOME/p5110/pvrsrvkm-ids.ko" && modinfo -F vermagic "$HOME/p5110/pvrsrvkm-ids.ko"
d=$(find "$E" -name dc_nohw.ko -newer "$LOG.config-saved" | head -1); [ -n "$d" ] && cp "$d" "$HOME/p5110/dc_nohw.ko" && ls -l "$HOME/p5110/dc_nohw.ko"
