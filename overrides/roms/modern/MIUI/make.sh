#!/bin/bash

systempath="$1"

prop_target="$1/product/etc/build.prop"
[ -f "$prop_target" ] || prop_target="$1/etc/build.prop"
[ -f "$prop_target" ] || prop_target="$1/build.prop"

if [ -f "$prop_target" ]; then
    for prop in \
        "ro.hardware.fp.fod=true" \
        "DEVICE_PROVISIONED=1"
    do
        key="${prop%%=*}"
        if ! grep -q "^${key}=" "$prop_target" 2>/dev/null; then
            echo "$prop" >> "$prop_target"
        fi
    done
    sed -i "/miui.notch/d" "$prop_target"
fi

if ls "$1/etc/device_features/"* >/dev/null 2>&1; then
    sed -i 's/<bool name="support_round_corner">true/<bool name="support_round_corner">false/' "$1/etc/device_features/"*
fi
