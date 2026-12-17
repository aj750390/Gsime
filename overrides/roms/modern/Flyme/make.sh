#!/bin/bash

prop_target="$1/product/etc/build.prop"
[ -f "$prop_target" ] || prop_target="$1/etc/build.prop"
[ -f "$prop_target" ] || prop_target="$1/build.prop"

if [ -f "$prop_target" ] && ! grep -q "^ro.bootprof.disable=" "$prop_target" 2>/dev/null; then
    echo "ro.bootprof.disable=1" >> "$prop_target"
fi
