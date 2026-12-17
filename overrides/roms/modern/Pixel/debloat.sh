#!/bin/bash

systempath="$1"

rm -rf "$1/app/datastatusnotification" \
       "$1/app/QAS_DVC_MSP_VZW" \
       "$1/app/VZWAPNLib" \
       "$1/app/vzw_msdc_api" \
       "$1/app/NfcNci" \
       "$1/priv-app/CNEService" \
       "$1/priv-app/DMService" \
       "$1/priv-app/VzwOmaTrigger" \
       "$1/priv-app/TagGoogle" \
       "$1/etc/permissions/com.google.android.camera.experimental2017.xml" \
       "$1/product/app/YouTube" \
       "$1/product/app/YouTubeMusicPrebuilt" \
       "$1/product/app/PrebuiltGmail" \
       "$1/product/app/Maps" \
       "$1/product/app/Drive" \
       "$1/product/app/DiagnosticsToolPrebuilt" \
       "$1/product/app/CalendarGooglePrebuilt" \
       "$1/product/app/NgaResources" \
       "$1/product/app/GoogleCamera" \
       "$1/product/app/WallpapersBReel"* \
       "$1/product/app/Music2" \
       "$1/product/app/Photos" \
       "$1/product/app/Videos" \
       "$1/product/app/DevicePolicyPrebuilt" \
       "$1/product/app/GoogleTTS" \
       "$1/product/app/MobileFeliCaMenuMainApp" \
       "$1/product/app/MobileFeliCaClient" \
       "$1/product/app/VZWAPNLib" \
       "$1/product/priv-app/TurboPrebuilt" \
       "$1/product/priv-app/TipsPrebuilt" \
       "$1/product/priv-app/BetaFeedback" \
       "$1/product/priv-app/HelpRtcPrebuilt" \
       "$1/product/priv-app/MyVerizonServices" \
       "$1/product/priv-app/OTAConfigPrebuilt" \
       "$1/product/priv-app/RecorderPrebuilt" \
       "$1/product/priv-app/SafetyHubLprPrebuilt" \
       "$1/product/priv-app/SafetyHubPrebuilt" \
       "$1/product/priv-app/ScribePrebuilt" \
       "$1/product/priv-app/ConnMO" \
       "$1/product/priv-app/DCMO" \
       "$1/product/priv-app/SprintDM" \
       "$1/product/priv-app/SprintHM" \
       "$1/product/priv-app/EuiccSupportPixel" \
       "$1/product/priv-app/EuiccGoogle" \
       "$1/product/priv-app/WfcActivation" \
       "$1/product/priv-app/AmbientSensePrebuilt" \
       "$1/product/priv-app/GoogleCamera" \
       "$1/product/priv-app/CarrierServices" \
       "$1/product/priv-app/AndroidAutoStubPrebuilt" \
       "$1/product/priv-app/DreamlinerPrebuilt" \
       "$1/product/priv-app/DreamlinerUpdater" \
       "$1/product/priv-app/HotwordEnrollment"* \
       "$1/product/overlay/PixelDocumentsUIOverlay" \
       "$1/system_ext/priv-app/GoogleFeedback" \
       "$1/system_ext/priv-app/PixelNfc" \
       "$1/system_ext/priv-app/YadaYada" \
       "$1/system_ext/priv-app/HbmSVManager" \
       "$1/system_ext/framework/com.android.hotwordenrollment"* \
       "$1/system_ext/framework/oat/arm/com.android.hotwordenrollment"* \
       "$1/system_ext/framework/oat/arm64/com.android.hotwordenrollment"*
