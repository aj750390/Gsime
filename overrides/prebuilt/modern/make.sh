#!/bin/bash

systempath="$1"
romdir="$2"
thispath="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

resolve_prop_file() {
    local target="$1"
    if [ -L "$target" ]; then
        local link_target
        link_target="$(readlink "$target")"
        if [[ "$link_target" == /* ]]; then
            target="$systempath/../${link_target#/}"
        else
            target="$(dirname "$target")/$link_target"
        fi
    fi
    echo "$target"
}

append_prop_if_missing() {
    local prop_file="$1"
    local key="$2"
    local value="$3"
    [ -f "$prop_file" ] || return 0
    if ! grep -q "^${key}=" "$prop_file" 2>/dev/null; then
        echo "${key}=${value}" >> "$prop_file"
    fi
}

# Copy safe GSI runtime scripts/init only (preserve native system libs, netd, binder, zygote, bpfloader)
rsync -ra "$thispath/system/" "$systempath/"

# Append Android 12+ manifest fixups to rw-system.sh if available
if [ -f "$thispath/../12/rw-system.add.sh" ]; then
    cat "$thispath/../12/rw-system.add.sh" >> "$systempath/bin/rw-system.sh"
fi
chmod 0755 "$systempath/bin/rw-system.sh" "$systempath/bin/phh-on-boot.sh" "$systempath/bin/vndk-detect" 2>/dev/null || true

# Copy basic permissions only if missing from the source ROM
for perm_file in android.hardware.telephony.ims.xml securelock.xml; do
    if [ ! -f "$systempath/etc/permissions/$perm_file" ] && [ -f "$thispath/../12/system/etc/permissions/$perm_file" ]; then
        mkdir -p "$systempath/etc/permissions"
        cp -fp "$thispath/../12/system/etc/permissions/$perm_file" "$systempath/etc/permissions/$perm_file"
    fi
done

# Cleanup empty selinux mappings
if [ -d "$systempath/system_ext/etc/selinux/mapping" ]; then
    find "$systempath/system_ext/etc/selinux/mapping/" -type f -empty -delete
fi

# Fix vendor CAF sepolicies when present
if [ -f "$systempath/etc/selinux/plat_property_contexts" ]; then
    "$thispath/../../scripts/sepolicy_prop_remover.sh" "$systempath/etc/selinux/plat_property_contexts" "device/qcom/sepolicy" > "$systempath/../../plat_property_contexts"
    mv "$systempath/../../plat_property_contexts" "$systempath/etc/selinux/plat_property_contexts"
fi
if [ -f "$systempath/etc/selinux/plat_sepolicy.cil" ]; then
    sed -i "/typetransition location_app/d" "$systempath/etc/selinux/plat_sepolicy.cil"
fi

# Drop reboot_on_failure from init.rc to avoid recovery loops on generic vendors
for initrc in "$systempath/etc/init/hw/init.rc" "$systempath/etc/init/init.rc"; do
    if [ -f "$initrc" ]; then
        sed -i "/reboot_on_failure/d" "$initrc"
    fi
done

# Select writable build.prop target on modern Android layouts
prop_target=""
if [ -f "$systempath/product/etc/build.prop" ]; then
    prop_target="$(resolve_prop_file "$systempath/product/etc/build.prop")"
elif [ -f "$systempath/etc/build.prop" ]; then
    prop_target="$(resolve_prop_file "$systempath/etc/build.prop")"
else
    prop_target="$(resolve_prop_file "$systempath/build.prop")"
fi

if [ -n "$prop_target" ] && [ -f "$prop_target" ]; then
    append_prop_if_missing "$prop_target" "ro.apex.updatable" "true"
    append_prop_if_missing "$prop_target" "ro.cp_system_other_odex" "0"
    append_prop_if_missing "$prop_target" "ro.nnapi.extensions.deny_on_product" "true"
fi
