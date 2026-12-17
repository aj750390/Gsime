#!/bin/bash

systempath="$1"

if [ -f "$1/bin/rw-system.sh" ]; then
    sed -i "/\/vendor\/etc\/audio /d" "$1/bin/rw-system.sh"
fi

if [ -f "$1/etc/feature_list" ]; then
    for i in \
        OP_FEATURE_AI_BOOST_PACKAGE \
        OP_FEATURE_APP_PRELOAD \
        OP_FEATURE_BUGREPORT \
        OP_FEATURE_OHPD \
        OP_FEATURE_OPDIAGNOSE \
        OP_FEATURE_PRELOAD_APP_TO_DATA \
        OP_FEATURE_SMART_BOOST
    do
        if grep -q "$i" "$1/etc/feature_list"; then
            sed -i -e "/$i/{n;d}" -e "$!N;/\n.*$i/!P;D" "$1/etc/feature_list"
            sed -i "/$i/d" "$1/etc/feature_list"
        fi
    done
fi
