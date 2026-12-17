#!/bin/bash

systempath="$1"

prop_target="$1/product/etc/build.prop"
[ -f "$prop_target" ] || prop_target="$1/etc/build.prop"
[ -f "$prop_target" ] || prop_target="$1/build.prop"

if [ -f "$prop_target" ]; then
    for prop in \
        "ro.support_one_handed_mode=true" \
        "ro.com.android.dataroaming=false" \
        "ro.com.google.clientidbase=android-google" \
        "ro.opa.eligible_device=true" \
        "qemu.hw.mainkeys=0"
    do
        key="${prop%%=*}"
        if ! grep -q "^${key}=" "$prop_target" 2>/dev/null; then
            echo "$prop" >> "$prop_target"
        fi
    done
    sed -i "/ro.sys.sdcardfs/d" "$prop_target"
fi

for seapp in \
    "$1/product/etc/selinux/product_seapp_contexts" \
    "$1/system_ext/etc/selinux/system_ext_seapp_contexts"
do
    [ -f "$seapp" ] && sed -i "/dataservice_app/d" "$seapp"
done

rm -rf "$1/system_ext/priv-app/HbmSVManager"
