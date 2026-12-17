#!/system/bin/sh

vndk="$(getprop persist.sys.vndk)"
[ -z "$vndk" ] && vndk="$(getprop ro.vndk.version | grep -oE '^[0-9]+')"

if [ "$vndk" = 26 ]; then
    resetprop ro.vndk.version 26
fi

setprop sys.usb.ffs.aio_compat true
setprop persist.adb.nonblocking_ffs false

fixSPL() {
    if [ "$(getprop ro.product.cpu.abi)" = "armeabi-v7a" ]; then
        setprop ro.keymaster.mod 'AOSP on ARM32'
    else
        setprop ro.keymaster.mod 'AOSP on ARM64'
    fi
    img="$(find /dev/block -type l -name kernel"$(getprop ro.boot.slot_suffix)" 2>/dev/null | grep by-name | head -n 1)"
    [ -z "$img" ] && img="$(find /dev/block -type l -name boot"$(getprop ro.boot.slot_suffix)" 2>/dev/null | grep by-name | head -n 1)"
    if [ -n "$img" ] && command -v getSPL >/dev/null 2>&1; then
        Arelease="$(getSPL "$img" android)"
        setprop ro.keymaster.xxx.release "$Arelease"
        setprop ro.keymaster.xxx.security_patch "$(getSPL "$img" spl)"

        getprop ro.vendor.build.fingerprint | grep -qiE '^samsung/' && return 0
        for f in \
            /vendor/lib64/hw/android.hardware.keymaster@3.0-impl-qti.so /vendor/lib/hw/android.hardware.keymaster@3.0-impl-qti.so \
            /system/lib64/vndk-26/libsoftkeymasterdevice.so /vendor/bin/teed \
            /system/lib64/vndk/libsoftkeymasterdevice.so /system/lib/vndk/libsoftkeymasterdevice.so \
            /system/lib/vndk-26/libsoftkeymasterdevice.so \
            /system/lib/vndk-27/libsoftkeymasterdevice.so /system/lib64/vndk-27/libsoftkeymasterdevice.so \
            /vendor/lib/libkeymaster3device.so /vendor/lib64/libkeymaster3device.so; do
            [ ! -f "$f" ] && continue
            ctxt="$(ls -lZ "$f" | grep -oE 'u:object_r:[^:]*:s0')"
            b="$(echo "$f" | tr / _)"

            cp -a "$f" "/mnt/phh/$b"
            sed -i \
                -e 's/ro.build.version.release/ro.keymaster.xxx.release/g' \
                -e 's/ro.build.version.security_patch/ro.keymaster.xxx.security_patch/g' \
                -e 's/ro.product.model/ro.keymaster.mod/g' \
                "/mnt/phh/$b"
            chcon "$ctxt" "/mnt/phh/$b"
            mount -o bind "/mnt/phh/$b" "$f"
        done
        if [ "$(getprop init.svc.keymaster-3-0)" = "running" ]; then
            setprop ctl.restart keymaster-3-0
        fi
        if [ "$(getprop init.svc.teed)" = "running" ]; then
            setprop ctl.restart teed
        fi
    fi
}

changeKeylayout() {
    [ -d /system/usr/keylayout ] || return 0
    cp -a /system/usr/keylayout /mnt/phh/keylayout
    changed=false

    if getprop ro.vendor.build.fingerprint | grep -qE -e "^samsung"; then
        changed=true
        cp /system/phh/samsung-gpio_keys.kl /mnt/phh/keylayout/gpio_keys.kl
        cp /system/phh/samsung-sec_touchscreen.kl /mnt/phh/keylayout/sec_touchscreen.kl
        chmod 0644 /mnt/phh/keylayout/gpio_keys.kl /mnt/phh/keylayout/sec_touchscreen.kl
    fi

    if getprop ro.vendor.build.fingerprint | grep -iq \
        -e xiaomi/polaris -e xiaomi/sirius -e xiaomi/dipper \
        -e xiaomi/wayne -e xiaomi/jasmine -e xiaomi/jasmine_sprout \
        -e xiaomi/platina -e xiaomi/perseus -e xiaomi/ysl \
        -e xiaomi/nitrogen -e xiaomi/daisy -e xiaomi/sakura \
        -e xiaomi/whyred -e xiaomi/tulip; then
        if [ ! -f /mnt/phh/keylayout/uinput-goodix.kl ]; then
            cp /system/phh/empty /mnt/phh/keylayout/uinput-goodix.kl
            chmod 0644 /mnt/phh/keylayout/uinput-goodix.kl
            changed=true
        fi
        if [ ! -f /mnt/phh/keylayout/uinput-fpc.kl ]; then
            cp /system/phh/empty /mnt/phh/keylayout/uinput-fpc.kl
            chmod 0644 /mnt/phh/keylayout/uinput-fpc.kl
            changed=true
        fi
    fi

    if getprop ro.vendor.build.fingerprint | grep -qi oneplus/oneplus6/oneplus6; then
        cp /system/phh/oneplus6-synaptics_s3320.kl /mnt/phh/keylayout/synaptics_s3320.kl
        chmod 0644 /mnt/phh/keylayout/synaptics_s3320.kl
        changed=true
    fi

    if getprop ro.vendor.build.fingerprint | grep -iq -e xiaomi/perseus -e xiaomi/cepheus; then
        cp /system/phh/mimix3-gpio-keys.kl /mnt/phh/keylayout/gpio-keys.kl
        chmod 0644 /mnt/phh/keylayout/gpio-keys.kl
        changed=true
    fi

    if getprop ro.vendor.build.fingerprint | grep -iq -E -e '^Sony/G834'; then
        cp /system/phh/sony-gpio-keys.kl /mnt/phh/keylayout/gpio-keys.kl
        chmod 0644 /mnt/phh/keylayout/gpio-keys.kl
        changed=true
    fi

    if [ "$changed" = true ]; then
        mount -o bind /mnt/phh/keylayout /system/usr/keylayout
        restorecon -R /system/usr/keylayout
    fi
}

if mount -o remount,rw /system 2>/dev/null; then
    resize2fs "$(grep ' /system ' /proc/mounts | cut -d ' ' -f 1)" || true
elif mount -o remount,rw / 2>/dev/null; then
    major="$(stat -c '%D' /. | sed -E 's/^([0-9a-f]+)([0-9a-f]{2})$/\1/g')"
    minor="$(stat -c '%D' /. | sed -E 's/^([0-9a-f]+)([0-9a-f]{2})$/\2/g')"
    mknod /dev/tmp-phh b $((0x$major)) $((0x$minor)) 2>/dev/null || true
    resize2fs /dev/root 2>/dev/null || true
    resize2fs /dev/tmp-phh 2>/dev/null || true
fi
mount -o remount,ro /system 2>/dev/null || true
mount -o remount,ro / 2>/dev/null || true

mkdir -p /mnt/phh/
mount -t tmpfs -o rw,nodev,relatime,mode=755,gid=0 none /mnt/phh || true
mkdir -p /mnt/phh/empty_dir
fixSPL
changeKeylayout

# Only bind legacy USB audio policy on older vendors where VNDK <= 30
if [ -n "$vndk" ] && [ "$vndk" -le 30 ] && [ -f /system/etc/usb_audio_policy_configuration.xml ] && [ -f /vendor/etc/usb_audio_policy_configuration.xml ]; then
    mount -o bind /system/etc/usb_audio_policy_configuration.xml /vendor/etc/usb_audio_policy_configuration.xml || true
fi

mount -o bind /system/phh/empty /vendor/bin/vendor.samsung.security.proca@1.0-service 2>/dev/null || true

if grep -q vendor.huawei.hardware.biometrics.fingerprint /vendor/manifest.xml 2>/dev/null; then
    mount -o bind /system/phh/huawei/fingerprint.kl /vendor/usr/keylayout/fingerprint.kl 2>/dev/null || true
fi

if ! grep -q android.hardware.biometrics.fingerprint /vendor/manifest.xml 2>/dev/null && ! grep -q android.hardware.biometrics.fingerprint /vendor/etc/vintf/manifest.xml 2>/dev/null; then
    mount -o bind /system/phh/empty /system/etc/permissions/android.hardware.fingerprint.xml 2>/dev/null || true
fi

if ! grep -q android.hardware.bluetooth /vendor/manifest.xml 2>/dev/null && ! grep -q android.hardware.bluetooth /vendor/etc/vintf/manifest.xml 2>/dev/null; then
    mount -o bind /system/phh/empty /system/etc/permissions/android.hardware.bluetooth.xml 2>/dev/null || true
    mount -o bind /system/phh/empty /system/etc/permissions/android.hardware.bluetooth_le.xml 2>/dev/null || true
fi

if getprop ro.hardware | grep -qF qcom && [ -f /sys/class/backlight/panel0-backlight/max_brightness ] &&
    grep -qvE '^255$' /sys/class/backlight/panel0-backlight/max_brightness; then
    setprop persist.sys.qcom-brightness "$(cat /sys/class/backlight/panel0-backlight/max_brightness)"
fi

if getprop ro.vendor.build.fingerprint | grep -qE 'Sony/'; then
    setprop persist.sys.qcom-brightness -1
fi

if [ -n "$vndk" ] && [ "$vndk" -lt 28 ] && [ -f /vendor/bin/hw/vendor.samsung.hardware.miscpower@1.0-service ]; then
    mount -o bind /system/phh/empty /vendor/bin/hw/android.hardware.power@1.0-service 2>/dev/null || true
fi

if [ "$vndk" = 27 ] || [ "$vndk" = 26 ]; then
    mount -o bind /system/phh/libnfc-nci-oreo.conf /system/etc/libnfc-nci.conf 2>/dev/null || true
fi

if [ -f /vendor/app/ims/ims.apk ]; then
    if (command -v busybox_phh >/dev/null 2>&1 && busybox_phh unzip -p /vendor/app/ims/ims.apk classes.dex 2>/dev/null | grep -qF -e Landroid/telephony/ims/feature/MmTelFeature -e Landroid/telephony/ims/feature/MMTelFeature) ||
       (command -v unzip >/dev/null 2>&1 && unzip -p /vendor/app/ims/ims.apk classes.dex 2>/dev/null | grep -qF -e Landroid/telephony/ims/feature/MmTelFeature -e Landroid/telephony/ims/feature/MMTelFeature); then
        mount -o bind /system/phh/empty /vendor/app/ims/ims.apk 2>/dev/null || true
    fi
fi

if getprop ro.hardware | grep -qF samsungexynos; then
    setprop debug.sf.latch_unsignaled 1
fi

if getprop ro.vendor.build.fingerprint | grep -iq -E -e 'huawei|honor' || getprop persist.sys.overlay.huawei | grep -iq -E -e 'true'; then
    p=/product/etc/nfc/libnfc_nxp_*_*.conf
    mount -o bind "$p" /system/etc/libnfc-nxp.conf 2>/dev/null ||
        mount -o bind /product/etc/libnfc-nxp.conf /system/etc/libnfc-nxp.conf 2>/dev/null || true

    p=/product/etc/nfc/libnfc_brcm_*_*.conf
    mount -o bind "$p" /system/etc/libnfc-brcm.conf 2>/dev/null ||
        mount -o bind /product/etc/libnfc-nxp.conf /system/etc/libnfc-nxp.conf 2>/dev/null || true

    mount -o bind /system/phh/libnfc-nci-huawei.conf /system/etc/libnfc-nci.conf 2>/dev/null || true
fi

if getprop ro.vendor.build.fingerprint | grep -qE -e ".*(crown|star)[q2]*lte.*" -e ".*(SC-0[23]K|SCV3[89]).*" && [ -n "$vndk" ] && [ "$vndk" -lt 28 ]; then
    for f in /vendor/lib/libfloatingfeature.so /vendor/lib64/libfloatingfeature.so; do
        [ ! -f "$f" ] && continue
        ctxt="$(ls -lZ "$f" | grep -oE 'u:object_r:[^:]*:s0')"
        b="$(echo "$f" | tr / _)"
        cp -a "$f" "/mnt/phh/$b"
        sed -i -e 's;/system/etc/floating_feature.xml;/system/ph/sam-9810-flo_feat.xml;g' "/mnt/phh/$b"
        chcon "$ctxt" "/mnt/phh/$b"
        mount -o bind "/mnt/phh/$b" "$f"
        setprop ro.audio.monitorRotation true
    done
fi

if getprop ro.vendor.build.fingerprint | grep -qiE '^samsung'; then
    if getprop ro.hardware | grep -q qcom; then
        setprop persist.sys.overlay.devinputjack false
    fi
    if getprop ro.hardware | grep -q -e samsungexynos7870 -e qcom; then
        if [ -n "$vndk" ] && [ "$vndk" -le 27 ]; then
            setprop persist.sys.phh.sdk_override /vendor/bin/hw/rild=27
        fi
    fi
fi

mount -o bind /mnt/phh/empty_dir /vendor/etc/audio 2>/dev/null || true

for f in /vendor/lib/hw/com.qti.chi.override.so /vendor/lib64/hw/com.qti.chi.override.so; do
    [ ! -f "$f" ] && continue
    ctxt="$(ls -lZ "$f" | grep -oE 'u:object_r:[^:]*:s0')"
    b="$(echo "$f" | tr / _)"
    cp -a "$f" "/mnt/phh/$b"
    sed -i -e 's/ro.product.manufacturer/sys.phh.xx.manufacturer/g' "/mnt/phh/$b"
    chcon "$ctxt" "/mnt/phh/$b"
    mount -o bind "/mnt/phh/$b" "$f"
    setprop sys.phh.xx.manufacturer "$(getprop ro.product.vendor.manufacturer)"
done

if [ -n "$(getprop ro.boot.product.hardware.sku)" ] && [ -z "$(getprop ro.hw.oemName)" ]; then
    setprop ro.hw.oemName "$(getprop ro.boot.product.hardware.sku)"
fi

if getprop ro.vendor.build.fingerprint | grep -qiE '^samsung/' && [ -n "$vndk" ] && [ "$vndk" -ge 28 ]; then
    setprop persist.sys.phh.samsung_fingerprint 0
fi

# Only override ro.product.first_api_level when vendor reports a legacy VNDK
if [ -n "$vndk" ]; then
    setprop ro.product.first_api_level "$vndk"
fi
