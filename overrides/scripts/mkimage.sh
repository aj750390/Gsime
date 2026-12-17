#!/bin/bash

# Project Capire le treble (CLT) by Erfan Abdi <erfangplus@gmail.com>

usage()
{
    echo "Usage: $0 <Path to GSI system> <Output Type> <System Partition Size> <Output File> [--old]"
    echo -e "\tPath to GSI system : Mount GSI and set mount point"
    echo -e "\tOutput type : AB or Aonly"
    echo -e "\tSystem Partition Size : set system Partition Size"
    echo -e "\tOutput File : set Output file path (system.img)"
    echo -e "\told : use ext4fs to make image"
}

if [ "$4" == "" ]; then
    echo "ERROR: Enter all needed parameters"
    usage
    exit 1
fi

systemdir="$1"
outputtype="$2"
syssize="$3"
output="$4"

LOCALDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tempdir="$LOCALDIR/../tmp"
toolsdir="$LOCALDIR/../tools"
HOST="$(uname)"
make_ext4fs="$toolsdir/$HOST/bin/make_ext4fs"

mkdir -p "$tempdir"
rm -f "$tempdir/file_contexts"
touch "$tempdir/file_contexts"
fcontexts="$tempdir/file_contexts"

echo "Prepare File Contexts"
p="/plat_file_contexts"
n="/nonplat_file_contexts"
for f in "$systemdir/system/etc/selinux" "$systemdir/system/vendor/etc/selinux"; do
    if [[ -f "$f$p" ]]; then
        sudo cat "$f$p" >> "$tempdir/file_contexts"
    fi
    if [[ -f "$f$n" ]]; then
        sudo cat "$f$n" >> "$tempdir/file_contexts"
    fi
done

# Include merged system_ext, product, and system_dlkm SELinux file_contexts
for sub_fc in \
    "$systemdir/system/system_ext/etc/selinux/system_ext_file_contexts:system_ext" \
    "$systemdir/system/product/etc/selinux/product_file_contexts:product" \
    "$systemdir/system/system_dlkm/etc/selinux/system_dlkm_file_contexts:system_dlkm"
do
    fc_path="${sub_fc%%:*}"
    fc_part="${sub_fc##*:}"
    if [[ -f "$fc_path" ]]; then
        sudo cat "$fc_path" >> "$tempdir/file_contexts"
        # Add /system/<part> mapping for rules written only against /<part>
        sudo awk -v part="$fc_part" '
            $0 ~ "^/" part "(/|\\(|$|[[:space:]])" {
                print "/system" $0
            }
        ' "$fc_path" >> "$tempdir/file_contexts"
    fi
done

if [[ -f "$tempdir/file_contexts" ]]; then
    {
        echo "/firmware(/.*)?         u:object_r:firmware_file:s0"
        echo "/bt_firmware(/.*)?      u:object_r:bt_firmware_file:s0"
        echo "/persist(/.*)?          u:object_r:mnt_vendor_file:s0"
        echo "/dsp                    u:object_r:rootfs:s0"
        echo "/oem                    u:object_r:rootfs:s0"
        echo "/op1                    u:object_r:rootfs:s0"
        echo "/op2                    u:object_r:rootfs:s0"
        echo "/charger_log            u:object_r:rootfs:s0"
        echo "/audit_filter_table     u:object_r:rootfs:s0"
        echo "/keydata                u:object_r:rootfs:s0"
        echo "/keyrefuge              u:object_r:rootfs:s0"
        echo "/omr                    u:object_r:rootfs:s0"
        echo "/publiccert.pem         u:object_r:rootfs:s0"
        echo "/sepolicy_version       u:object_r:rootfs:s0"
        echo "/cust                   u:object_r:rootfs:s0"
        echo "/donuts_key             u:object_r:rootfs:s0"
        echo "/v_key                  u:object_r:rootfs:s0"
        echo "/carrier                u:object_r:rootfs:s0"
        echo "/dqmdbg                 u:object_r:rootfs:s0"
        echo "/ADF                    u:object_r:rootfs:s0"
        echo "/APD                    u:object_r:rootfs:s0"
        echo "/asdf                   u:object_r:rootfs:s0"
        echo "/batinfo                u:object_r:rootfs:s0"
        echo "/voucher                u:object_r:rootfs:s0"
        echo "/xrom                   u:object_r:rootfs:s0"
        echo "/custom                 u:object_r:rootfs:s0"
        echo "/cpefs                  u:object_r:rootfs:s0"
        echo "/modem                  u:object_r:rootfs:s0"
        echo "/module_hashes          u:object_r:rootfs:s0"
        echo "/pds                    u:object_r:rootfs:s0"
        echo "/tombstones             u:object_r:rootfs:s0"
        echo "/factory                u:object_r:rootfs:s0"
        echo "/oneplus(/.*)?          u:object_r:rootfs:s0"
        echo "/addon.d                u:object_r:rootfs:s0"
        echo "/op_odm                 u:object_r:rootfs:s0"
        echo "/avb                    u:object_r:rootfs:s0"
        echo "/system_dlkm(/.*)?      u:object_r:rootfs:s0"
        echo "/vendor_dlkm(/.*)?      u:object_r:rootfs:s0"
        echo "/odm_dlkm(/.*)?         u:object_r:rootfs:s0"
        echo "/mi_ext(/.*)?           u:object_r:rootfs:s0"
        echo "/my_product(/.*)?       u:object_r:rootfs:s0"
        echo "/my_stock(/.*)?         u:object_r:rootfs:s0"
        echo "/my_ext(/.*)?           u:object_r:rootfs:s0"
        echo "/my_bigball(/.*)?       u:object_r:rootfs:s0"
        echo "/my_carrier(/.*)?       u:object_r:rootfs:s0"
        echo "/my_company(/.*)?       u:object_r:rootfs:s0"
        echo "/my_country(/.*)?       u:object_r:rootfs:s0"
        echo "/my_engineering(/.*)?   u:object_r:rootfs:s0"
        echo "/my_heytap(/.*)?        u:object_r:rootfs:s0"
        echo "/my_manifest(/.*)?      u:object_r:rootfs:s0"
        echo "/my_odm(/.*)?           u:object_r:rootfs:s0"
        echo "/my_operator(/.*)?      u:object_r:rootfs:s0"
        echo "/my_preload(/.*)?       u:object_r:rootfs:s0"
        echo "/my_region(/.*)?        u:object_r:rootfs:s0"
    } >> "$tempdir/file_contexts"
    fcontexts="$tempdir/file_contexts"
fi

sudo rm -rf "$systemdir/persist" "$systemdir/bt_firmware" "$systemdir/firmware" "$systemdir/dsp" "$systemdir/cache"
sudo mkdir -p "$systemdir/bt_firmware" "$systemdir/persist" "$systemdir/firmware" "$systemdir/dsp" "$systemdir/cache"

if [ "$5" == "--old" ]; then
    if [ "$outputtype" == "Aonly" ]; then
        sudo "$make_ext4fs" -T "1230768000" -I "256" -j "0" -S "$fcontexts" -l "$syssize" -L system -a system -s "$output" "$systemdir/system" || exit 1
    else
        sudo "$make_ext4fs" -T "1230768000" -I "256" -j "0" -S "$fcontexts" -l "$syssize" -L / -a / -s "$output" "$systemdir/" || exit 1
    fi
else
    inode_count="$(sudo find "$systemdir" | wc -l)"
    inode_count=$((inode_count + 16384))
    if [ "$outputtype" == "Aonly" ]; then
        sudo python3 "$toolsdir/mkuserimg_mke2fs.py" "$systemdir/system" "$output" ext4 "/system" "$syssize" "$fcontexts" -j "0" -T "1230768000" -L "system" -I "256" -i "$inode_count" -M "/system" -m "0" || exit 1
    else
        sudo python3 "$toolsdir/mkuserimg_mke2fs.py" "$systemdir/" "$output" ext4 "/" "$syssize" "$fcontexts" -j "0" -T "1230768000" -L "/" -I "256" -i "$inode_count" -M "/" -m "0" || exit 1
    fi
fi
