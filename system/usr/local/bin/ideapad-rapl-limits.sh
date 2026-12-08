#!/usr/bin/env bash
# ==============================================================================
# Intel Core Ultra 9 285H (Arrow Lake-H) Cool-Performance Power & Uncore Tuner
# Targets 2-3W idle on battery (via XHCI/LPSS runtime PM, Wi-Fi PSM, Uncore cap)
# while preserving snappy UI/burst response in Balanced & Quiet profiles.
# ==============================================================================
set -u
iw reg set TR 2>/dev/null || true

RAPL_DIR="/sys/class/powercap/intel-rapl/intel-rapl:0"
PLATFORM_PROF="balanced"
if [ -r /sys/firmware/acpi/platform_profile ]; then
    PLATFORM_PROF="$(cat /sys/firmware/acpi/platform_profile 2>/dev/null || echo balanced)"
fi

# Detect AC or Battery (1 if no Mains/USB charger is online)
IS_ON_BATTERY=1
for sup in /sys/class/power_supply/*; do
    t="$(cat "$sup/type" 2>/dev/null || true)"
    if [ "$t" = "Mains" ] || [ "$t" = "USB" ]; then
        if [ "$(cat "$sup/online" 2>/dev/null)" = "1" ]; then
            IS_ON_BATTERY=0
            break
        fi
    fi
done

if [ "$IS_ON_BATTERY" -eq 1 ]; then
    # Battery: unlock XHCI + LPSS deep SoC idle (2-3W idle), cool 40-48C chassis, crisp bursts
    PL1=22000000
    PL2=36000000
    UNCORE_MAX=3200000
    XE_PROFILE="power_saving"
    EPP="balance_power"
    NVME_LAT="15000"
    WIFI_PS="on"
    LPSS_TOUCH_CTRL="auto"
    USB_CTRL="auto"
    if [ "$PLATFORM_PROF" = "performance" ]; then
        PL1=28000000
        PL2=42000000
        UNCORE_MAX=3400000
        EPP="balance_performance"
    fi
else
    # AC: Silent-Cool Sweet-Spot Max Performance (quiet balanced fan curve + 38W/52W RAPL)
    UNCORE_MAX=3800000
    NVME_LAT="5500"
    WIFI_PS="off"
    LPSS_TOUCH_CTRL="on"
    USB_CTRL="on"
    case "$PLATFORM_PROF" in
        low-power)
            PL1=28000000
            PL2=45000000
            XE_PROFILE="base"
            EPP="balance_performance"
            ;;
        performance)
            PL1=34000000
            PL2=42000000
            XE_PROFILE="base"
            EPP="balance_performance"
            ;;
        *)
            PL1=30000000
            PL2=38000000
            XE_PROFILE="base"
            EPP="balance_performance"
            ;;
    esac
fi

# 1. RAPL PL1/PL2 caps
if [ -d "$RAPL_DIR" ]; then
    echo "$PL1" > "$RAPL_DIR/constraint_0_power_limit_uw" 2>/dev/null || true
    echo "$PL2" > "$RAPL_DIR/constraint_1_power_limit_uw" 2>/dev/null || true
fi

# 2. Arrow Lake Uncore / Ring scaling
for umax in /sys/devices/system/cpu/intel_uncore_frequency/*/max_freq_khz; do
    [ -w "$umax" ] && echo "$UNCORE_MAX" > "$umax" 2>/dev/null || true
done

# 3. HWP Dynamic Boost + EPP + allow CPU C3 deep idle
if [ -w /sys/devices/system/cpu/intel_pstate/hwp_dynamic_boost ]; then
    echo 1 > /sys/devices/system/cpu/intel_pstate/hwp_dynamic_boost 2>/dev/null || true
fi
for epp in /sys/devices/system/cpu/cpufreq/policy*/energy_performance_preference; do
    [ -w "$epp" ] && echo "$EPP" > "$epp" 2>/dev/null || true
done
C3_VAL=0; for c3 in /sys/devices/system/cpu/cpu*/cpuidle/state3/disable; do [ -w "$c3" ] && echo "$C3_VAL" > "$c3" 2>/dev/null || true; done

# 4. PCIe ASPM L1.1/L1.2 + Runtime PM for SoC/GPU/xHCI/LPSS (key to breaking Package C2 lock)
[ -w /sys/module/pcie_aspm/parameters/policy ] && echo "powersupersave" > /sys/module/pcie_aspm/parameters/policy 2>/dev/null || true
for dev in 0000:00:02.0 0000:00:0d.0 0000:00:15.2 0000:00:15.3 0000:00:19.0 0000:00:19.1 0000:00:1f.5; do
    [ -w "/sys/bus/pci/devices/$dev/power/control" ] && echo "auto" > "/sys/bus/pci/devices/$dev/power/control" 2>/dev/null || true
done
if [ -w /sys/bus/pci/devices/0000:00:15.0/power/autosuspend_delay_ms ]; then
    echo 2000 > /sys/bus/pci/devices/0000:00:15.0/power/autosuspend_delay_ms 2>/dev/null || true
fi
[ -w /sys/bus/pci/devices/0000:00:15.0/power/control ] && echo "$LPSS_TOUCH_CTRL" > /sys/bus/pci/devices/0000:00:15.0/power/control 2>/dev/null || true
[ -w /sys/bus/pci/devices/0000:00:14.0/power/control ] && echo "$USB_CTRL" > /sys/bus/pci/devices/0000:00:14.0/power/control 2>/dev/null || true
[ -w /sys/bus/pci/devices/0000:01:00.0/d3cold_allowed ] && echo "0" > /sys/bus/pci/devices/0000:01:00.0/d3cold_allowed 2>/dev/null || true

# USB remote-wakeup-safe autosuspend on Battery
for usbdev in /sys/bus/usb/devices/usb3 /sys/bus/usb/devices/3-1 /sys/bus/usb/devices/3-10; do
    if [ -d "$usbdev/power" ]; then
        [ -w "$usbdev/power/wakeup" ] && echo "enabled" > "$usbdev/power/wakeup" 2>/dev/null || true
        if [ "$IS_ON_BATTERY" -eq 1 ] && [ "$usbdev" != "/sys/bus/usb/devices/usb3" ]; then
            [ -w "$usbdev/power/autosuspend_delay_ms" ] && echo 3000 > "$usbdev/power/autosuspend_delay_ms" 2>/dev/null || true
        fi
        [ -w "$usbdev/power/control" ] && echo "$USB_CTRL" > "$usbdev/power/control" 2>/dev/null || true
    fi
done

# 5. Intel Xe GT0/GT1 SLPC profile + Wi-Fi 802.11 PSM + NVMe APST latency
for gp in /sys/class/drm/card0/device/tile0/gt*/freq0/power_profile; do
    [ -w "$gp" ] && echo "$XE_PROFILE" > "$gp" 2>/dev/null || true
done
if command -v iw >/dev/null 2>&1; then
    for iface in $(iw dev 2>/dev/null | awk '$1=="Interface"{print $2}'); do
        iw dev "$iface" set power_save "$WIFI_PS" 2>/dev/null || true
    done
fi
[ -w /sys/module/nvme_core/parameters/default_ps_max_latency_us ] && echo "$NVME_LAT" > /sys/module/nvme_core/parameters/default_ps_max_latency_us 2>/dev/null || true

# 6. Unblock PSYS (intel-rapl:1) & tune AC/Battery PCIe ASPM + Xe iGPU PM/max_freq + compositor priority
PSYS_DIR="/sys/class/powercap/intel-rapl/intel-rapl:1"
if [ "$IS_ON_BATTERY" -eq 1 ]; then
    [ -w "$PSYS_DIR/constraint_0_power_limit_uw" ] && echo 45000000 > "$PSYS_DIR/constraint_0_power_limit_uw" 2>/dev/null || true
    [ -w "$PSYS_DIR/constraint_1_power_limit_uw" ] && echo 65000000 > "$PSYS_DIR/constraint_1_power_limit_uw" 2>/dev/null || true
    [ -w /sys/module/pcie_aspm/parameters/policy ] && echo powersupersave > /sys/module/pcie_aspm/parameters/policy 2>/dev/null || true
    [ -w /sys/bus/pci/devices/0000:00:02.0/power/control ] && echo auto > /sys/bus/pci/devices/0000:00:02.0/power/control 2>/dev/null || true
else
    [ -w "$PSYS_DIR/constraint_0_power_limit_uw" ] && echo 85000000 > "$PSYS_DIR/constraint_0_power_limit_uw" 2>/dev/null || true
    [ -w "$PSYS_DIR/constraint_1_power_limit_uw" ] && echo 115000000 > "$PSYS_DIR/constraint_1_power_limit_uw" 2>/dev/null || true
    [ -w /sys/module/pcie_aspm/parameters/policy ] && echo default > /sys/module/pcie_aspm/parameters/policy 2>/dev/null || true
    [ -w /sys/bus/pci/devices/0000:00:02.0/power/control ] && echo on > /sys/bus/pci/devices/0000:00:02.0/power/control 2>/dev/null || true
    RP0=$(cat /sys/class/drm/card0/device/tile0/gt0/freq0/rp0_freq 2>/dev/null || echo 2350)
    [ -w /sys/class/drm/card0/device/tile0/gt0/freq0/max_freq ] && echo "$RP0" > /sys/class/drm/card0/device/tile0/gt0/freq0/max_freq 2>/dev/null || true
    GS_PID=$(pgrep -x Hyprland || pgrep -x gnome-shell 2>/dev/null | head -n 1)
    [ -n "$GS_PID" ] && renice -n -10 -p "$GS_PID" >/dev/null 2>&1 || true
fi

# 7. Zero allocation compaction stalls (THP defer) & RT scheduling for Wayland compositor
echo defer > /sys/kernel/mm/transparent_hugepage/defrag 2>/dev/null || true
GS_PID=$(pgrep -x Hyprland || pgrep -x gnome-shell 2>/dev/null | head -n 1)
if [ -n "$GS_PID" ]; then
    for tid in /proc/$GS_PID/task/*; do
        t="${tid##*/}"
        [ -n "$t" ] && chrt -R -r -p 1 "$t" >/dev/null 2>&1 || true
    done
fi

# 8. Prevent PCIe D3 wake micro-stutters on AC for NVMe, Audio, Wi-Fi, I2C, USB4 (keep auto on Battery)
PCI_PM_CTRL="auto"
[ "$IS_ON_BATTERY" -eq 0 ] && PCI_PM_CTRL="on"
for dev in /sys/class/nvme/nvme0/power/control \
           /sys/bus/pci/devices/0000:02:00.0/power/control \
           /sys/bus/pci/devices/0000:00:1f.3/power/control \
           /sys/bus/pci/devices/0000:01:00.0/power/control \
           /sys/bus/pci/devices/0000:00:0d.*/power/control \
           /sys/bus/pci/devices/0000:00:15.*/power/control \
           /sys/bus/pci/devices/0000:00:19.*/power/control; do
    [ -w "$dev" ] && echo "$PCI_PM_CTRL" > "$dev" 2>/dev/null || true
done

# 9. SSD & RAM dynamic AC/Battery maximization (zero battery impact)
if [ "$IS_ON_BATTERY" -eq 0 ]; then
    echo 0 > /sys/module/nvme_core/parameters/default_ps_max_latency_us 2>/dev/null || true
    for ra in /sys/block/nvme*/queue/read_ahead_kb; do [ -w "$ra" ] && echo 512 > "$ra" 2>/dev/null || true; done
    for umin in /sys/devices/system/cpu/intel_uncore_frequency/*/min_freq_khz; do [ -w "$umin" ] && echo 1200000 > "$umin" 2>/dev/null || true; done
    sysctl -q -w vm.swappiness=135 vm.vfs_cache_pressure=50 vm.dirty_background_bytes=134217728 vm.dirty_bytes=536870912 2>/dev/null || true
else
    echo 5500 > /sys/module/nvme_core/parameters/default_ps_max_latency_us 2>/dev/null || true
    for ra in /sys/block/nvme*/queue/read_ahead_kb; do [ -w "$ra" ] && echo 128 > "$ra" 2>/dev/null || true; done
    for umin in /sys/devices/system/cpu/intel_uncore_frequency/*/min_freq_khz; do [ -w "$umin" ] && echo 400000 > "$umin" 2>/dev/null || true; done
    sysctl -q -w vm.swappiness=135 vm.vfs_cache_pressure=100 vm.dirty_background_bytes=67108864 vm.dirty_bytes=268435456 2>/dev/null || true
fi

# 99. Battery spike limiter: no boost-on-wakeup, cap burst freq/PL2 (restored on AC)
if [ "$IS_ON_BATTERY" -eq 1 ]; then
    # keep hwp_dynamic_boost=1 for race-to-idle
    echo 36000000 > "$RAPL_DIR/constraint_1_power_limit_uw" 2>/dev/null || true
    for f in /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_max_freq; do
        lim=4400000; hw=$(cat "${f%scaling_max_freq}cpuinfo_max_freq" 2>/dev/null || echo "$lim")
        [ "$hw" -lt "$lim" ] && lim=$hw
        echo "$lim" > "$f" 2>/dev/null || true
    done
else
    # AC Sweet-Spot: 4.8 GHz P-core cap avoids noisy 5.4 GHz voltage/heat spikes; E-cores full 4.5 GHz
    for f in /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_max_freq; do
        lim=4300000; hw=$(cat "${f%scaling_max_freq}cpuinfo_max_freq" 2>/dev/null || echo "$lim")
        [ "$hw" -lt "$lim" ] && lim=$hw
        echo "$lim" > "$f" 2>/dev/null || true
    done
fi

# Cap Xe iGPU max_freq on Battery (1200 MHz) vs full 2350 MHz on AC
for xf in /sys/class/drm/card0/device/tile0/gt*/freq0/max_freq; do
    if [ -w "$xf" ]; then
        [ "$IS_ON_BATTERY" -eq 1 ] && echo 1600 > "$xf" 2>/dev/null || echo 2350 > "$xf" 2>/dev/null || true
    fi
done

[ -w /sys/bus/pci/devices/0000:00:02.0/d3cold_allowed ] && echo 0 > /sys/bus/pci/devices/0000:00:02.0/d3cold_allowed 2>/dev/null || true
