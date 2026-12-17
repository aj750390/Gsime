#!/bin/bash

systempath="$1"

rm -rf "$1/priv-app/FindDevice" \
       "$1/priv-app/MiuiFindDevice" \
       "$1/priv-app/DiracAudioControlService" \
       "$1/app/FingerprintExtensionService" \
       "$1/app/NQNfcNci" \
       "$1/mi_ext/priv-app/FindDevice" \
       "$1/mi_ext/priv-app/MiuiFindDevice"
