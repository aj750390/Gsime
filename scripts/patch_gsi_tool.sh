#!/usr/bin/env bash
set -euo pipefail

# Patches a cloned ErfanGSIsmod workspace (and its Firmware_extractor) for Android 9-18
# including Android 17 (API 37) and Android 18 (API 38) support.

GSI_TOOL_DIR="${1:?Usage: $0 <GSI-Tool dir> [overrides dir]}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OVERRIDES_DIR="${2:-$SCRIPT_DIR/../overrides}"

if [ ! -d "$GSI_TOOL_DIR" ] || [ ! -f "$GSI_TOOL_DIR/make.sh" ]; then
    echo "ERROR: Invalid GSI-Tool directory: $GSI_TOOL_DIR" >&2
    exit 1
fi

echo "Installing Gsime overrides into $GSI_TOOL_DIR..."
cp -rf "$OVERRIDES_DIR/prebuilt/modern" "$GSI_TOOL_DIR/prebuilt/"
mkdir -p "$GSI_TOOL_DIR/roms/modern"
cp -rf "$OVERRIDES_DIR/roms/modern/"* "$GSI_TOOL_DIR/roms/modern/"
cp -f "$OVERRIDES_DIR/scripts/getinfo.sh" "$GSI_TOOL_DIR/scripts/getinfo.sh"
cp -f "$OVERRIDES_DIR/scripts/mkimage.sh" "$GSI_TOOL_DIR/scripts/mkimage.sh"
cp -f "$OVERRIDES_DIR/scripts/propcleannerS.sh" "$GSI_TOOL_DIR/scripts/propcleannerS.sh"

find "$GSI_TOOL_DIR/prebuilt/modern" "$GSI_TOOL_DIR/roms/modern" "$GSI_TOOL_DIR/scripts" \
    -type f \( -name "*.sh" -o -name "vndk-detect" \) -exec chmod +x {} +

# Fix integer floor division and python3 shebang in mkuserimg_mke2fs scripts (never touch ELF/JAR binaries)
for f in "$GSI_TOOL_DIR"/tools/mkuserimg_mke2fs*; do
    [ -f "$f" ] || continue
    sed -i -E 's|^#!/usr/bin/env python$|#!/usr/bin/env python3|' "$f"
    sed -i -E 's|/ 4096|// 4096|g' "$f"
    sed -i -E 's|/ block_size|// block_size|g' "$f"
    sed -i -E 's|/int\(block_size\)|//int(block_size)|g' "$f"
    sed -i -E 's|str\(blocks\)|str(int(float(blocks)))|g' "$f"
    sed -i -E 's|str\(int\(blocks\)\)|str(int(float(blocks)))|g' "$f"
done

python3 - "$GSI_TOOL_DIR" << 'PYEOF'
import os
import re
import sys

tool_dir = sys.argv[1]


def read_text(rel_path):
    path = os.path.join(tool_dir, rel_path)
    with open(path, "r", encoding="utf-8", errors="surrogateescape") as fh:
        return path, fh.read()


def write_text(path, content):
    with open(path, "w", encoding="utf-8", errors="surrogateescape") as fh:
        fh.write(content)


def replace_once(text, old, new, label):
    if new in text:
        return text
    if old not in text:
        raise RuntimeError(f"Expected anchor not found for {label}")
    return text.replace(old, new, 1)


# 1. Patch setup.sh for Ubuntu 24.04 compatibility
setup_path, setup_txt = read_text("setup.sh")
setup_txt = setup_txt.replace("simg2img ", "android-sdk-libsparse-utils ")
setup_txt = setup_txt.replace(" backports.lzma", "")
setup_txt = setup_txt.replace(
    "python3 -m pip install $PIP_ARGS --upgrade pip",
    "python3 -m pip install $PIP_ARGS --upgrade pip || true",
)
setup_txt = setup_txt.replace(
    "python3 -m pip install $PIP_ARGS wheel setuptools",
    "python3 -m pip install $PIP_ARGS --ignore-installed wheel setuptools",
)
setup_txt = setup_txt.replace(
    'python3 -m pip install $PIP_ARGS "protobuf>=3.19.0,<3.21.0" pycryptodome',
    'python3 -m pip install $PIP_ARGS --ignore-installed "protobuf>=3.19.0,<3.21.0" pycryptodome',
)
write_text(setup_path, setup_txt)


# 2. Patch prebuilt/common/rw-system.add.sh for VNDK-free Android 15-18 vendors
rw_add_path, rw_add_txt = read_text("prebuilt/common/rw-system.add.sh")
if "GSIME_VNDK_GUARD" not in rw_add_txt:
    rw_add_txt = replace_once(
        rw_add_txt,
        'mount -o bind /system/lib/vndk-"$vndk"/libgui.so /vendor/lib/libgui_vendor.so || true',
        '# GSIME_VNDK_GUARD\nif [ -n "$vndk" ]; then\nmount -o bind /system/lib/vndk-"$vndk"/libgui.so /vendor/lib/libgui_vendor.so || true',
        "rw-system.add.sh vndk start",
    )
    rw_add_txt = replace_once(
        rw_add_txt,
        'mount -o bind /system/lib64/vndk-sp-"$vndk"/libcutils.so /vendor/lib64/vndk-sp/libcutils.so || true',
        'mount -o bind /system/lib64/vndk-sp-"$vndk"/libcutils.so /vendor/lib64/vndk-sp/libcutils.so || true\nfi',
        "rw-system.add.sh vndk end",
    )
    rw_add_txt = rw_add_txt.replace(
        "vendor_overlays=$(ls /vendor/overlay)",
        "vendor_overlays=$(ls /vendor/overlay 2>/dev/null || true)",
    )
    rw_add_txt = rw_add_txt.replace(
        'if [ "$vndk" -lt 29 ]; then',
        'if [ -n "$vndk" ] && [ "$vndk" -lt 29 ]; then',
    )
    rw_add_txt = rw_add_txt.replace(
        "mount -o bind /system/phh/empty /vendor/overlay",
        "mount -o bind /mnt/phh/empty_dir /vendor/overlay || true",
    )
    write_text(rw_add_path, rw_add_txt)


# 3. Patch prebuilt/common/make.sh for symlinked system/build.prop and Android 13-18 adb props
common_make_path, common_make_txt = read_text("prebuilt/common/make.sh")
if "GSIME_COMMON_PROP_SAFE" not in common_make_txt:
    common_make_txt = replace_once(
        common_make_txt,
        "## Props\n# Append props\ncat $thispath/build.prop >> $1/build.prop",
        """## Props
# GSIME_COMMON_PROP_SAFE
_common_prop="$1/build.prop"
if [ -L "$_common_prop" ] && [ -f "$1/etc/build.prop" ]; then
    _common_prop="$1/etc/build.prop"
fi
[ -f "$_common_prop" ] && cat "$thispath/build.prop" >> "$_common_prop" """,
        "prebuilt/common/make.sh prop append",
    )
    common_make_txt = common_make_txt.replace("$1/build.prop", "$_common_prop")
    common_make_txt = common_make_txt.replace(
        "if grep -q ADDITIONAL_BUILD_PROPERTIES $_common_prop; then",
        'if [ -f "$_common_prop" ] && grep -q ADDITIONAL_BUILD_PROPERTIES "$_common_prop"; then',
    )
    common_make_txt = common_make_txt.replace(
        "if grep -q post_process_props $1/product/etc/build.prop; then",
        'if [ -f "$1/product/etc/build.prop" ] && grep -q post_process_props "$1/product/etc/build.prop"; then',
    )
    common_make_txt = common_make_txt.replace(
        "sed -i \"s/ro.adb.secure=1/ro.adb.secure=0/g\" $_common_prop",
        'sed -i "s/ro.adb.secure=1/ro.adb.secure=0/g" "$_common_prop" 2>/dev/null || true\n[ -f "$1/product/etc/build.prop" ] && sed -i "s/ro.adb.secure=1/ro.adb.secure=0/g" "$1/product/etc/build.prop"\n[ -f "$1/system_ext/etc/build.prop" ] && sed -i "s/ro.adb.secure=1/ro.adb.secure=0/g" "$1/system_ext/etc/build.prop"',
    )
    write_text(common_make_path, common_make_txt)


# 4. Patch url2GSI.sh (partitions, :A target mapping, and EROFS userspace fallback)
url2gsi_path, url2gsi_txt = read_text("url2GSI.sh")
if "GSIME_URL2GSI_PATCHED" not in url2gsi_txt:
    url2gsi_txt = replace_once(
        url2gsi_txt,
        'PARTITIONS="system vendor cust odm oem factory product xrom systemex system_ext reserve india system_dlkm vendor_dlkm"',
        'PARTITIONS="system vendor cust odm oem factory product xrom systemex system_ext reserve india system_dlkm vendor_dlkm odm_dlkm system_other opproduct oppo_product preload_common mi_ext my_product my_stock my_ext my_bigball my_carrier my_company my_country my_engineering my_heytap my_manifest my_odm my_operator my_preload my_region prism optics"',
        "url2GSI PARTITIONS",
    )
    url2gsi_txt = replace_once(
        url2gsi_txt,
        'if [[ "$TARGET_INPUT" == *"Aonly"* ]]; then',
        'if [[ "$TARGET_INPUT" == *"Aonly"* ]] || [[ "$TARGET_INPUT" == *":A" ]] || [[ "$TARGET_INPUT" == "A" ]]; then',
        "url2GSI Aonly input",
    )
    mount_old = """MOUNT()
{
    for p in $PARTITIONS; do
        if [[ -e "$1/$p.img" ]]; then
            # Convert sparse images to raw before mounting
            if file "$1/$p.img" | grep -q "Android sparse image"; then
                echo "Unsparsing $p.img..."
                simg2img "$1/$p.img" "$1/$p.raw.img" && mv "$1/$p.raw.img" "$1/$p.img"
            fi
            mkdir -p "$1/$p"
            printf "$p " >> "$1/mounted.txt"
            if [ $(uname) == Linux ]; then
                sudo mount -o loop,ro "$1/$p.img" "$1/$p"
            elif [ $(uname) == Darwin ]; then
                fuse-ext2 "$1/$p.img" "$1/$p"
            fi
        fi
    done
}"""
    mount_new = """# GSIME_URL2GSI_PATCHED
is_erofs_img()
{
    local magic
    magic=$(dd if="$1" bs=1 skip=1024 count=4 2>/dev/null | od -A n -tx1 | tr -d ' \\n')
    [ "$magic" = "e2e1f5e0" ]
}

MOUNT()
{
    rm -f "$1/mounted.txt"
    for p in $PARTITIONS; do
        if [[ -e "$1/$p.img" ]]; then
            # Convert sparse images to raw before mounting (magic 3aff26ed little-endian)
            local sparse_magic
            sparse_magic=$(dd if="$1/$p.img" bs=1 count=4 2>/dev/null | od -A n -tx1 | tr -d ' \\n')
            if [ "$sparse_magic" = "3aff26ed" ] || file "$1/$p.img" 2>/dev/null | grep -q "Android sparse image"; then
                echo "Unsparsing $p.img..."
                simg2img "$1/$p.img" "$1/$p.raw.img" && mv "$1/$p.raw.img" "$1/$p.img"
            fi
            mkdir -p "$1/$p"
            local ready=false
            if [ "$(uname)" == "Linux" ]; then
                if sudo mount -o loop,ro "$1/$p.img" "$1/$p" 2>/dev/null; then
                    ready=true
                elif is_erofs_img "$1/$p.img" || file "$1/$p.img" 2>/dev/null | grep -qi "erofs"; then
                    rmdir "$1/$p" 2>/dev/null || true
                    if command -v fsck.erofs >/dev/null 2>&1; then
                        echo "Extracting EROFS partition $p via fsck.erofs..."
                        if sudo fsck.erofs --extract="$1/$p" "$1/$p.img"; then
                            ready=true
                        fi
                    elif command -v erofsfuse >/dev/null 2>&1; then
                        mkdir -p "$1/$p"
                        if sudo erofsfuse "$1/$p.img" "$1/$p"; then
                            ready=true
                        fi
                    fi
                elif [ -f "$TOOLS_DIR/ext4extract/ext4extract.py" ]; then
                    echo "Mount failed for $p.img; trying ext4extract fallback..."
                    if sudo python3 "$TOOLS_DIR/ext4extract/ext4extract.py" -D "$1/$p" "$1/$p.img"; then
                        ready=true
                    fi
                fi
            elif [ "$(uname)" == "Darwin" ]; then
                if fuse-ext2 "$1/$p.img" "$1/$p"; then
                    ready=true
                fi
            fi

            if [ "$ready" = true ] && [ -n "$(ls -A "$1/$p" 2>/dev/null)" ]; then
                printf "%s " "$p" >> "$1/mounted.txt"
            else
                echo "Warning: Failed to mount or extract $p.img"
                [ "$p" = "system" ] && return 1
            fi
        fi
    done
}"""
    url2gsi_txt = replace_once(url2gsi_txt, mount_old, mount_new, "url2GSI MOUNT()")
    write_text(url2gsi_path, url2gsi_txt)


# 5. Patch tools/Firmware_extractor/extractor.sh (if present) for modern ZSTD payload.bin & partitions
extractor_rel = "tools/Firmware_extractor/extractor.sh"
if os.path.isfile(os.path.join(tool_dir, extractor_rel)):
    ext_path, ext_txt = read_text(extractor_rel)
    if "GSIME_EXTRACTOR_PATCHED" not in ext_txt:
        ext_txt = replace_once(
            ext_txt,
            'PARTITIONS="system vendor cust odm oem factory product xrom modem dtbo boot recovery tz systemex oppo_product preload_common system_ext system_other opproduct reserve india my_preload my_odm my_stock my_operator my_country my_product my_company my_engineering my_heytap"',
            'PARTITIONS="system vendor cust odm oem factory product xrom modem dtbo boot recovery tz systemex oppo_product preload_common system_ext system_other opproduct reserve india system_dlkm vendor_dlkm odm_dlkm mi_ext my_preload my_odm my_stock my_operator my_country my_product my_company my_engineering my_heytap my_bigball my_manifest my_region prism optics"',
            "extractor PARTITIONS",
        )
        # Support raw payload.bin in the magic check
        ext_txt = replace_once(
            ext_txt,
            'if [[ ! $(7z l -ba "$romzip" | grep ".*system.ext4.tar.*\\|.*.tar\\|.*chunk\\|system\\/build.prop\\|system.new.dat\\|system_new.img\\|system.img\\|system-sign.img\\|system.bin\\|payload.bin\\|.*.zip\\|.*.rar\\|.*rawprogram*\\|system.sin\\|.*system_.*\\.sin\\|system-p\\|super\\|UPDATE.APP\\|.*.pac\\|.*.nb0" | grep -v ".*chunk.*\\.so$") ]]; then',
            'RAW_MAGIC=$(head -c4 "$romzip" 2>/dev/null | tr -d "\\0")\nif [[ "$RAW_MAGIC" != "CrAU" ]] && [[ ! $(7z l -ba "$romzip" | grep ".*system.ext4.tar.*\\|.*.tar\\|.*chunk\\|system\\/build.prop\\|system.new.dat\\|system_new.img\\|system.img\\|system-sign.img\\|system.bin\\|payload.bin\\|.*.zip\\|.*.rar\\|.*rawprogram*\\|system.sin\\|.*system_.*\\.sin\\|system-p\\|super\\|UPDATE.APP\\|.*.pac\\|.*.nb0" | grep -v ".*chunk.*\\.so$") ]]; then',
            "extractor raw payload check",
        )
        payload_old = """elif [[ $(7z l -ba "$romzip" | grep payload.bin) ]]; then
    echo "AB OTA detected"
    7z e -y "$romzip" payload.bin 2>/dev/null >> $tmpdir/zip.log
    python3 "$LOCALDIR/tools/extract_android_ota_payload/extract_android_ota_payload.py" payload.bin $tmpdir
    for partition in $PARTITIONS; do
        [[ -e "$tmpdir/$partition.img" ]] && mv "$tmpdir/$partition.img" "$outdir/$partition.img"
    done
    rm payload.bin
    rm -rf "$tmpdir"
    exit"""
        payload_new = """elif [[ "$RAW_MAGIC" == "CrAU" ]] || [[ $(7z l -ba "$romzip" | grep payload.bin) ]]; then
    # GSIME_EXTRACTOR_PATCHED
    echo "AB OTA detected"
    if command -v payload_dumper >/dev/null 2>&1; then
        PART_FILTER="$(echo "$PARTITIONS" | tr ' ' ',')"
        if ! payload_dumper -i "$PART_FILTER" -o "$tmpdir" "$romzip"; then
            if [[ "$RAW_MAGIC" != "CrAU" ]]; then
                7z e -y "$romzip" payload.bin 2>/dev/null >> $tmpdir/zip.log
                payload_dumper -i "$PART_FILTER" -o "$tmpdir" payload.bin
            else
                exit 1
            fi
        fi
    else
        if [[ "$RAW_MAGIC" != "CrAU" ]]; then
            7z e -y "$romzip" payload.bin 2>/dev/null >> $tmpdir/zip.log
            python3 "$LOCALDIR/tools/extract_android_ota_payload/extract_android_ota_payload.py" payload.bin $tmpdir
        else
            python3 "$LOCALDIR/tools/extract_android_ota_payload/extract_android_ota_payload.py" "$romzip" $tmpdir
        fi
    fi
    for partition in $PARTITIONS; do
        [[ -s "$tmpdir/$partition.img" ]] && mv "$tmpdir/$partition.img" "$outdir/$partition.img"
    done
    rm -f payload.bin
    rm -rf "$tmpdir"
    exit"""
        ext_txt = replace_once(ext_txt, payload_old, payload_new, "extractor payload block")
        write_text(ext_path, ext_txt)

# Keep patched Firmware_extractor intact even when url2GSI.sh runs outside GitHub Actions
update_path, update_txt = read_text("update.sh")
if "GSIME_EXTRACTOR_PATCHED" not in update_txt:
    update_txt = replace_once(
        update_txt,
        'elif [ -z "$GITHUB_ACTIONS" ] && [ -z "$CI" ]; then',
        'elif [ -z "$GITHUB_ACTIONS" ] && [ -z "$CI" ] && ! grep -q "GSIME_EXTRACTOR_PATCHED" "$TOOLS_DIR/Firmware_extractor/extractor.sh" 2>/dev/null; then',
        "update.sh preserve patched extractor",
    )
    write_text(update_path, update_txt)


# 6. Patch make.sh for Android 9-18 (including 17 & 18), modern partitions, symlinked build.prop, modern prebuilt/roms, and ext4 size retry
make_path, make_txt = read_text("make.sh")
if "GSIME_MAKE_PATCHED" not in make_txt:
    copy_old = """if [ "$sourcetype" == "Aonly" ]; then
    echo "Warning: Aonly source detected, using P AOSP ramdisk"
    cd "$systemdir"
    tar xf "$prebuiltdir/ABrootDir.tar"
    cd "$LOCALDIR"
    echo "Making copy of source rom to temp"
    ( cd "$systempath" ; sudo tar cf - . ) | ( cd "$systemdir/system" ; sudo tar xf - )
    cd "$LOCALDIR"
    sed -i "/ro.build.system_root_image/d" "$systemdir/system/build.prop"
    sed -i "/ro.build.ab_update/d" "$systemdir/system/build.prop"
    echo "ro.build.system_root_image=false" >> "$systemdir/system/build.prop"
else
    echo "Making copy of source rom to temp"
    ( cd "$systempath" ; sudo tar cf - . ) | ( cd "$systemdir" ; sudo tar xf - )
    if [[ -e "$sourcepath/mounted.txt" ]]; then
        for p in `cat "$sourcepath/mounted.txt"`; do
            [[ $p = system ]] && continue
            [[ $p = vendor ]] && continue
            if [[ -L "$systemdir/system/$p" ]]; then
                rm -rf "$systemdir/system/$p"
                mkdir "$systemdir/system/$p"
                rm -rf "$systemdir/$p"
                ln -s "/system/$p" "$systemdir/$p"
                ( cd "$sourcepath/$p" ; sudo tar cf - . ) | ( cd "$systemdir/system/$p" ; sudo tar xf - )
            fi
        done
    fi
    cd "$LOCALDIR"
    sed -i "/ro.build.system_root_image/d" "$systemdir/system/build.prop"
    sed -i "/ro.build.ab_update/d" "$systemdir/system/build.prop"
    echo "ro.build.system_root_image=true" >> "$systemdir/system/build.prop"
fi

# Detect is the src treble ro.treble.enabled=true
istreble=`cat $systemdir/system/build.prop | grep ro.treble.enabled | cut -d "=" -f 2`
if [[ ! "$istreble" == "true" ]]; then
    echo "The source is not treble supported"
    exit 1
fi

# Detect Source API level
if grep -q ro.build.version.release_or_codename $systemdir/system/build.prop; then
    sourcever=`grep ro.build.version.release_or_codename $systemdir/system/build.prop | cut -d "=" -f 2`
else
    sourcever=`grep ro.build.version.release $systemdir/system/build.prop | cut -d "=" -f 2`
fi
if [ $(echo $sourcever | cut -d "." -f 2) == 0 ]; then
    sourcever=$(echo $sourcever | cut -d "." -f 1)
fi

# Allow Android 9 through 16
flag=false
case "$sourcever" in
    *"9"*) flag=true ;;
    *"10"*) flag=true ;;
    *"11"*) flag=true ;;
    *"12"*) flag=true ;;
    *"13"*|*"14"*|*"15"*|*"16"*) flag=true ;;
esac
if [ "$flag" == "false" ]; then
    echo "$sourcever is not supported"
    exit 1
fi

# Detect rom folder and handle fallback for modern versions
patchver="$sourcever"
if [[ ! -d "$romsdir/$patchver/$romtype" ]]; then
    echo "No direct profile found for $romtype on Android $sourcever. Finding latest base..."
    for v in 12 11 10 9; do
        if [[ -d "$romsdir/$v/$romtype" ]]; then
            patchver="$v"
            echo "Using Android $patchver profile as fallback base"
            break
        fi
    done
fi"""

    copy_new = """# GSIME_MAKE_PATCHED
resolve_sys_prop_file() {
    local candidate="$1"
    if [ -L "$candidate" ]; then
        local link_target
        link_target="$(readlink "$candidate")"
        if [[ "$link_target" == /system/* ]]; then
            candidate="$systemdir$link_target"
        elif [[ "$link_target" == /* ]]; then
            candidate="$systemdir/system$link_target"
        else
            candidate="$(dirname "$candidate")/$link_target"
        fi
    fi
    echo "$candidate"
}

get_primary_sys_prop() {
    local resolved
    resolved="$(resolve_sys_prop_file "$systemdir/system/build.prop")"
    if [ -f "$resolved" ]; then
        echo "$resolved"
    elif [ -f "$systemdir/system/etc/build.prop" ]; then
        echo "$systemdir/system/etc/build.prop"
    elif [ -f "$systemdir/build.prop" ]; then
        echo "$systemdir/build.prop"
    else
        echo "$systemdir/system/build.prop"
    fi
}

read_sys_prop() {
    local key="$1"
    local files=()
    local f resolved
    for f in "$systemdir/system/build.prop" "$systemdir/system/etc/build.prop" "$systemdir/build.prop" "$systemdir/etc/build.prop"; do
        resolved="$(resolve_sys_prop_file "$f")"
        [ -f "$resolved" ] && files+=("$resolved")
    done
    [ ${#files[@]} -eq 0 ] && return 0
    grep -h "^${key}=" "${files[@]}" 2>/dev/null | head -n 1 | cut -d "=" -f 2- | tr -d '\\r'
}

if [ "$sourcetype" == "Aonly" ]; then
    echo "Warning: Aonly source detected, using P AOSP ramdisk"
    cd "$systemdir"
    tar xf "$prebuiltdir/ABrootDir.tar"
    cd "$LOCALDIR"
    echo "Making copy of source rom to temp"
    ( cd "$systempath" ; sudo tar --numeric-owner -cf - . ) | ( cd "$systemdir/system" ; sudo tar --numeric-owner -xf - )
    cd "$LOCALDIR"
    _propf="$(get_primary_sys_prop)"
    if [ -f "$_propf" ]; then
        sudo sed -i "/ro.build.system_root_image/d" "$_propf"
        sudo sed -i "/ro.build.ab_update/d" "$_propf"
        echo "ro.build.system_root_image=false" | sudo tee -a "$_propf" >/dev/null
    fi
else
    echo "Making copy of source rom to temp"
    ( cd "$systempath" ; sudo tar --numeric-owner -cf - . ) | ( cd "$systemdir" ; sudo tar --numeric-owner -xf - )
    if [[ -e "$sourcepath/mounted.txt" ]]; then
        for p in $(cat "$sourcepath/mounted.txt"); do
            case "$p" in
                system|vendor|odm|vendor_dlkm|odm_dlkm|system_dlkm)
                    continue
                    ;;
            esac
            if [ -n "$(ls -A "$sourcepath/$p" 2>/dev/null)" ]; then
                if [[ -L "$systemdir/system/$p" ]] || \
                   [[ -d "$systemdir/$p" && -z "$(ls -A "$systemdir/$p" 2>/dev/null)" ]] || \
                   [[ -d "$systemdir/system/$p" && -z "$(ls -A "$systemdir/system/$p" 2>/dev/null)" ]]; then
                    echo "Merging partition $p into /system/$p..."
                    sudo rm -rf "$systemdir/system/$p"
                    sudo mkdir -p "$systemdir/system/$p"
                    sudo rm -rf "$systemdir/$p"
                    sudo ln -s "/system/$p" "$systemdir/$p"
                    ( cd "$sourcepath/$p" ; sudo tar --numeric-owner -cf - . ) | ( cd "$systemdir/system/$p" ; sudo tar --numeric-owner -xf - )
                fi
            fi
        done
    fi
    cd "$LOCALDIR"
    _propf="$(get_primary_sys_prop)"
    if [ -f "$_propf" ]; then
        sudo sed -i "/ro.build.system_root_image/d" "$_propf"
        sudo sed -i "/ro.build.ab_update/d" "$_propf"
        echo "ro.build.system_root_image=true" | sudo tee -a "$_propf" >/dev/null
    fi
fi

# Detect Treble support across system/etc/vendor build.prop files
istreble="$(read_sys_prop ro.treble.enabled)"
if [[ -z "$istreble" ]] && [[ -f "$sourcepath/vendor/build.prop" ]]; then
    istreble="$(grep -h "^ro.treble.enabled=" "$sourcepath/vendor/build.prop" 2>/dev/null | head -n 1 | cut -d "=" -f 2- | tr -d '\\r')"
fi
if [[ "$istreble" != "true" ]]; then
    echo "The source is not treble supported"
    exit 1
fi

# Detect Source Android version (supports Android 9 through 18, including preview/beta SDK 37/38)
raw_ver="$(read_sys_prop ro.build.version.release_or_codename)"
[[ -z "$raw_ver" ]] && raw_ver="$(read_sys_prop ro.system.build.version.release_or_codename)"
[[ -z "$raw_ver" ]] && raw_ver="$(read_sys_prop ro.build.version.release)"
[[ -z "$raw_ver" ]] && raw_ver="$(read_sys_prop ro.system.build.version.release)"
sdk_ver="$(read_sys_prop ro.build.version.sdk)"
[[ -z "$sdk_ver" ]] && sdk_ver="$(read_sys_prop ro.system.build.version.sdk)"
preview_sdk="$(read_sys_prop ro.build.version.preview_sdk)"
[[ -z "$preview_sdk" ]] && preview_sdk="$(read_sys_prop ro.system.build.version.preview_sdk)"
codename_ver="$(read_sys_prop ro.build.version.codename)"
[[ -z "$codename_ver" ]] && codename_ver="$(read_sys_prop ro.system.build.version.codename)"

sourcever=""
if [ -n "${GSI_ANDROID_VERSION:-}" ] && [ "${GSI_ANDROID_VERSION}" != "auto" ]; then
    sourcever="${GSI_ANDROID_VERSION}"
elif [[ "$raw_ver" =~ ^([0-9]+)(\.[0-9]+)?$ ]]; then
    sourcever="${BASH_REMATCH[1]}"
else
    case "$raw_ver" in
        *CinnamonBun*|*Cinnamon*) sourcever="17" ;;
        *Baklava*) sourcever="16" ;;
        *VanillaIceCream*) sourcever="15" ;;
        *UpsideDownCake*) sourcever="14" ;;
        *Tiramisu*) sourcever="13" ;;
    esac
    if [[ -z "$sourcever" ]] && [[ "$sdk_ver" =~ ^[0-9]+$ ]]; then
        case "$sdk_ver" in
            28) sourcever="9" ;;
            29) sourcever="10" ;;
            30) sourcever="11" ;;
            31|32) sourcever="12" ;;
            33) sourcever="13" ;;
            34) sourcever="14" ;;
            35) sourcever="15" ;;
            36)
                if [ -n "$preview_sdk" ] && [ "$preview_sdk" != "0" ] && [ "$codename_ver" != "REL" ]; then
                    sourcever="17"
                else
                    sourcever="16"
                fi
                ;;
            37)
                if [ -n "$preview_sdk" ] && [ "$preview_sdk" != "0" ] && [ "$codename_ver" != "REL" ]; then
                    sourcever="18"
                else
                    sourcever="17"
                fi
                ;;
            38) sourcever="18" ;;
            *)
                if [ "$sdk_ver" -ge 33 ]; then
                    sourcever="$((sdk_ver - 20))"
                fi
                ;;
        esac
    fi
    if [[ -z "$sourcever" ]]; then
        rel_only="$(read_sys_prop ro.build.version.release)"
        [[ -z "$rel_only" ]] && rel_only="$(read_sys_prop ro.system.build.version.release)"
        if [[ "$rel_only" =~ ^([0-9]+)(\.[0-9]+)?$ ]]; then
            sourcever="${BASH_REMATCH[1]}"
        fi
    fi
fi

# Allow Android 9 through 18
flag=false
if [[ "$sourcever" =~ ^(9|1[0-8])$ ]]; then
    flag=true
fi
if [ "$flag" == "false" ]; then
    echo "Android version '$raw_ver' (sdk='$sdk_ver', resolved='$sourcever') is not supported"
    exit 1
fi
echo "Detected Android version: $sourcever (raw='$raw_ver', sdk='${sdk_ver:-unknown}')"

# Detect rom folder and handle fallback for modern versions (Android 13-18)
patchver="$sourcever"
if [[ ! -d "$romsdir/$patchver/$romtype" ]]; then
    if [ "$sourcever" -ge 13 ] 2>/dev/null && [[ -d "$romsdir/modern/$romtype" ]]; then
        patchver="modern"
        echo "Using modern ROM profile for $romtype (Android $sourcever)"
    else
        echo "No direct profile found for $romtype on Android $sourcever. Finding latest base..."
        for v in 12 11 10 9; do
            if [[ -d "$romsdir/$v/$romtype" ]]; then
                patchver="$v"
                echo "Using Android $patchver profile as fallback base"
                break
            fi
        done
    fi
fi"""

    make_txt = replace_once(make_txt, copy_old, copy_new, "make.sh copy/version block")

    # Safely check is_modern for numeric Android 12-18 (even if patchver="modern")
    make_txt = replace_once(
        make_txt,
        'if [ "$sourcever" -ge 12 ] 2>/dev/null; then',
        'if [[ "$sourcever" =~ ^[0-9]+$ ]] && [ "$sourcever" -ge 12 ]; then',
        "make.sh is_modern check",
    )

    # Guard VNDK & prebuilt application for Android 13-18 (VNDK removed in Android 15+)
    vndk_prebuilt_old = """# Apply VNDK fix
if [[ -f "$prebuiltdir/vendor_vndk/make$patchver.sh" ]]; then
    $prebuiltdir/vendor_vndk/make$patchver.sh "$systemdir/system" 2>/dev/null
elif [[ -f "$prebuiltdir/vendor_vndk/make11.sh" ]]; then
    $prebuiltdir/vendor_vndk/make11.sh "$systemdir/system" 2>/dev/null
fi

# Apply prebuilts
if [[ -d "$prebuiltdir/$patchver" ]]; then
    $prebuiltdir/$patchver/make.sh "$systemdir/system" "$romsdir/$patchver/$romtype" 2>/dev/null
    $prebuiltdir/$patchver/makeroot.sh "$systemdir" "$romsdir/$patchver/$romtype" 2>/dev/null
elif [[ -d "$prebuiltdir/11" ]]; then
    $prebuiltdir/11/make.sh "$systemdir/system" "$romsdir/$patchver/$romtype" 2>/dev/null
    $prebuiltdir/11/makeroot.sh "$systemdir" "$romsdir/$patchver/$romtype" 2>/dev/null
fi

$prebuiltdir/common/make.sh "$systemdir/system" "$romsdir/$patchver/$romtype" 2>/dev/null"""

    vndk_prebuilt_new = """# Apply VNDK fix only on Android 9-14 (VNDK was deprecated/removed in Android 15+)
if [ "$sourcever" -lt 15 ] 2>/dev/null; then
    if [[ -f "$prebuiltdir/vendor_vndk/make$patchver.sh" ]]; then
        $prebuiltdir/vendor_vndk/make$patchver.sh "$systemdir/system" 2>/dev/null
    elif [[ -f "$prebuiltdir/vendor_vndk/make12.sh" ]]; then
        $prebuiltdir/vendor_vndk/make12.sh "$systemdir/system" 2>/dev/null
    elif [[ -f "$prebuiltdir/vendor_vndk/make11.sh" ]]; then
        $prebuiltdir/vendor_vndk/make11.sh "$systemdir/system" 2>/dev/null
    fi
fi

# Apply prebuilts (use safe modern prebuilts for Android 13-18)
prebuiltver="$patchver"
if [ "$sourcever" -ge 13 ] 2>/dev/null && [[ -d "$prebuiltdir/modern" ]]; then
    prebuiltver="modern"
fi
if [[ -d "$prebuiltdir/$prebuiltver" ]]; then
    $prebuiltdir/$prebuiltver/make.sh "$systemdir/system" "$romsdir/$patchver/$romtype" 2>/dev/null
    $prebuiltdir/$prebuiltver/makeroot.sh "$systemdir" "$romsdir/$patchver/$romtype" 2>/dev/null
elif [[ -d "$prebuiltdir/11" ]]; then
    $prebuiltdir/11/make.sh "$systemdir/system" "$romsdir/$patchver/$romtype" 2>/dev/null
    $prebuiltdir/11/makeroot.sh "$systemdir" "$romsdir/$patchver/$romtype" 2>/dev/null
fi

$prebuiltdir/common/make.sh "$systemdir/system" "$romsdir/$patchver/$romtype" 2>/dev/null
# Do not force ro.vndk.version=27 on Android 15+ builds where VNDK is absent
if [ "$sourcever" -ge 15 ] 2>/dev/null; then
    rm -rf "$systemdir/system/etc/init/init.gsi.rc" "$systemdir/system/etc/init/gsi"
fi"""

    make_txt = replace_once(make_txt, vndk_prebuilt_old, vndk_prebuilt_new, "make.sh vndk/prebuilt block")

    makea_old = """    if [[ -f "$prebuiltdir/$patchver/makeA.sh" ]]; then
        $prebuiltdir/$patchver/makeA.sh "$systemdir/system" 2>/dev/null"""
    makea_new = """    if [[ -f "$prebuiltdir/$prebuiltver/makeA.sh" ]]; then
        $prebuiltdir/$prebuiltver/makeA.sh "$systemdir/system" 2>/dev/null"""
    make_txt = replace_once(make_txt, makea_old, makea_new, "make.sh makeA prebuiltver")

    # Fix display ID editing for symlinked build.prop and add safe ext4 sizing + retry
    tail_old = """if [[ $(grep "ro.build.display.id" $systemdir/system/build.prop) ]]; then
    displayid="ro.build.display.id"
elif [[ $(grep "ro.system.build.id" $systemdir/system/build.prop) ]]; then
    displayid="ro.system.build.id"
elif [[ $(grep "ro.build.id" $systemdir/system/build.prop) ]]; then
    displayid="ro.build.id"
fi
displayid2=$(echo "$displayid" | sed 's/\\./\\\\./g')
bdisplay=$(grep "$displayid" $systemdir/system/build.prop | sed 's/\\./\\\\./g; s:/:\\\\/:g; s/\\,/\\\\,/g; s/\\ /\\\\ /g')
sed -i "s/$bdisplay/$displayid2=Built\\.with\\.ErfanGSI\\.Tools/" $systemdir/system/build.prop

# Getting system size and add approximately 5% on it just for free space
systemsize=`du -sk $systemdir | awk '{$1*=1024;$1=int($1*1.05);printf $1}'`
bytesToHuman() {
    b=${1:-0}; d=''; s=0; S=(Bytes {K,M,G,T,P,E,Z,Y}iB)
    while ((b > 1024)); do
        d="$(printf ".%02d" $((b % 1024 * 100 / 1024)))"
        b=$((b / 1024))
        let s++
    done
    echo "$b$d ${S[$s]}"
}
echo "Raw Image Size: $(bytesToHuman $systemsize)" >> "$outputinfo"

echo "Creating Image: $outputimagename"
if [ "$sourcever" == "9" ]; then
    useold="--old"
fi
$scriptsdir/mkimage.sh $systemdir $outputtype $systemsize $output $useold > $tempdir/mkimage.log"""

    tail_new = """_disp_prop=""
for _cand in "$(get_primary_sys_prop)" "$systemdir/system/etc/build.prop" "$systemdir/system/build.prop"; do
    _cand="$(resolve_sys_prop_file "$_cand")"
    [ -f "$_cand" ] || continue
    if grep -qE "^(ro\\.build\\.display\\.id|ro\\.system\\.build\\.id|ro\\.build\\.id)=" "$_cand" 2>/dev/null; then
        _disp_prop="$_cand"
        break
    fi
done
if [ -n "$_disp_prop" ]; then
    displayid=""
    for _k in ro.build.display.id ro.system.build.id ro.build.id; do
        if grep -q "^${_k}=" "$_disp_prop" 2>/dev/null; then
            displayid="$_k"
            break
        fi
    done
    if [ -n "$displayid" ]; then
        sudo sed -i -E "s|^${displayid//./\\.}=.*|${displayid}=Built.with.ErfanGSI.Tools|" "$_disp_prop"
    fi
fi

# Getting system size with ext4 metadata headroom (+15% + 128MiB, 4KiB aligned)
systemsize=$(du -sk "$systemdir" | awk '{s=int($1*1024*1.15)+134217728; printf "%.0f", int(s/4096)*4096}')
bytesToHuman() {
    b=${1:-0}; d=''; s=0; S=(Bytes {K,M,G,T,P,E,Z,Y}iB)
    while ((b > 1024)); do
        d="$(printf ".%02d" $((b % 1024 * 100 / 1024)))"
        b=$((b / 1024))
        let s++
    done
    echo "$b$d ${S[$s]}"
}

echo "Creating Image: $outputimagename"
useold=""
if [ "$sourcever" == "9" ]; then
    useold="--old"
fi
if ! $scriptsdir/mkimage.sh "$systemdir" "$outputtype" "$systemsize" "$output" $useold > "$tempdir/mkimage.log" 2>&1; then
    echo "Initial image creation failed, retrying with larger ext4 headroom..."
    systemsize=$(du -sk "$systemdir" | awk '{s=int($1*1024*1.25)+268435456; printf "%.0f", int(s/4096)*4096}')
    if ! $scriptsdir/mkimage.sh "$systemdir" "$outputtype" "$systemsize" "$output" $useold > "$tempdir/mkimage.log" 2>&1; then
        echo "ERROR: mkimage.sh failed!"
        cat "$tempdir/mkimage.log" || true
        exit 1
    fi
fi
if [ ! -s "$output" ]; then
    echo "ERROR: Output image is missing or empty: $output"
    cat "$tempdir/mkimage.log" || true
    exit 1
fi
echo "Raw Image Size: $(bytesToHuman $systemsize)" >> "$outputinfo" """

    make_txt = replace_once(make_txt, tail_old, tail_new, "make.sh tail/mkimage block")
    write_text(make_path, make_txt)

print("All Gsime patches applied successfully.")
PYEOF
