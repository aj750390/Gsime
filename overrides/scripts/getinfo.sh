#!/bin/bash
SYSTEMDIR="$1"

PROP_FILES=()
for p in \
    "$SYSTEMDIR"/build*.prop \
    "$SYSTEMDIR"/etc/build*.prop \
    "$SYSTEMDIR"/product/etc/build*.prop \
    "$SYSTEMDIR"/system_ext/etc/build*.prop
do
    if [ -f "$p" ]; then
        PROP_FILES+=("$p")
    fi
done

read_prop() {
    local key="$1"
    [ ${#PROP_FILES[@]} -eq 0 ] && return 0
    grep -oP "(?<=^${key}=).*" -h "${PROP_FILES[@]}" 2>/dev/null | tr -d '\r' | head -n 1
}

flavor="$(read_prop ro.build.flavor)"
[[ -z "${flavor}" ]] && flavor="$(read_prop ro.system.build.flavor)"
[[ -z "${flavor}" ]] && flavor="$(read_prop ro.build.type)"

release="$(read_prop ro.build.version.release)"
[[ -z "${release}" ]] && release="$(read_prop ro.system.build.version.release)"
[[ -z "${release}" ]] && release="$(read_prop ro.build.version.release_or_codename)"
[[ -z "${release}" ]] && release="$(read_prop ro.system.build.version.release_or_codename)"

sdk="$(read_prop ro.build.version.sdk)"
[[ -z "${sdk}" ]] && sdk="$(read_prop ro.system.build.version.sdk)"

id="$(read_prop ro.build.id)"
[[ -z "${id}" ]] && id="$(read_prop ro.system.build.id)"

incremental="$(read_prop ro.build.version.incremental)"
[[ -z "${incremental}" ]] && incremental="$(read_prop ro.system.build.version.incremental)"

tags="$(read_prop ro.build.tags)"
[[ -z "${tags}" ]] && tags="$(read_prop ro.system.build.tags)"

fingerprint="$(read_prop ro.build.fingerprint)"
[[ -z "${fingerprint}" ]] && fingerprint="$(read_prop ro.system.build.fingerprint)"

brand="$(read_prop ro.product.brand)"
[[ -z "${brand}" ]] && brand="$(read_prop ro.product.system.brand)"
[[ -z "${brand}" ]] && brand="$(echo "$fingerprint" | cut -d / -f1)"

model="$(read_prop ro.product.model)"
[[ -z "${model}" ]] && model="$(read_prop ro.product.system.model)"

codename="$(read_prop ro.product.device)"
[[ -z "${codename}" ]] && codename="$(read_prop ro.product.system.device)"
[[ -z "${codename}" ]] && codename="$(echo "$fingerprint" | cut -d / -f3 | cut -d : -f1)"
[[ -z "${codename}" ]] && codename="$(read_prop ro.build.fota.version | cut -d - -f1)"

spl="$(read_prop ro.build.version.security_patch)"

description="$(read_prop ro.build.description)"
[[ -z "${description}" ]] && description="$(read_prop ro.system.build.description)"
[[ -z "${description}" ]] && description="$flavor $release $id $incremental $tags"

printf "Android Version: %s
SDK Level: %s
Brand: %s
Model: %s
Codename: %s
Build Type: %s
Build Number: %s
Incremental: %s
Tags: %s
Security Patch: %s
Fingerprint: %s
Description: %s
" "$release" "$sdk" "$brand" "$model" "$codename" "$flavor" "$id" "$incremental" "$tags" "$spl" "$fingerprint" "$description"
