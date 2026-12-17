# Gsime

GitHub Actions OEM GSI builder built on `ErfanGSIsmod` with support for **Android 9 through Android 18** (including **Android 17 / API 37** and **Android 18 / API 38**).

## Features

- **Android 9–18 Support**: Detects `ro.build.version.release_or_codename`, `ro.build.version.release`, `ro.build.version.sdk`, preview SDKs, and codenames (including `CinnamonBun`, API 37, and API 38) across both `system/build.prop` and `system/etc/build.prop`, with an optional `android_version` workflow override.
- **Modern OTA & Partition Extraction**: Uses `payload-dumper-rust` (supporting `ZSTD`, `PUFFDIFF`, `LZ4DIFF`, and parallel extraction) and `erofs-utils` (`fsck.erofs --extract` fallback for ZSTD/MicroLZMA/16K-block EROFS partitions).
- **VNDK-Free & Modern System Preservation (Android 13–18)**: Preserves native Android 13–18 `libbinder.so`, `libhidlbase.so`, `netd`, `zygote`, and `bpfloader`/`netbpfload` configs instead of overwriting them with Android 12 binaries, and omits legacy Android 12 VNDK APEX injection and `ro.vndk.version=27` fallbacks on Android 15–18 builds.
- **Dynamic Partition Merging**: Merges `product`, `system_ext`, `mi_ext`, and OPlus `my_*` system-side partitions into the GSI while excluding vendor/kernel partitions (`vendor`, `odm`, `vendor_dlkm`, `odm_dlkm`, `system_dlkm`) and including `product`/`system_ext` SELinux `file_contexts`.
- **Supported ROM Types**: `Pixel`, `Generic`, `HyperOS`, `MIUI`, `OxygenOS`, `OneUI`, `ColorOS`, `Flyme`, `Nubia`.
