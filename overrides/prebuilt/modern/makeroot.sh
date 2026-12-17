#!/bin/bash

rootpath="$1"

for ueventd in "$rootpath/ueventd.rc" "$rootpath/system/etc/ueventd.rc" "$rootpath/etc/ueventd.rc"; do
    if [ -f "$ueventd" ]; then
        sudo sed -i "s|/dev/uinput               0660   uhid       uhid|/dev/uinput               0660   system     bluetooth|" "$ueventd"
    fi
done
