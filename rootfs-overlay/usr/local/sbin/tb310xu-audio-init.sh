#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
# Wait briefly for async AW88166 firmware load to register card 0
for i in $(seq 1 20); do
    if [ -e /proc/asound/card0 ]; then
        break
    fi
    sleep 1
done
[ -e /proc/asound/card0 ] || exit 0
amixer -c 0 cset name="I2S1_HD_Mux" Low_Jitter >/dev/null 2>&1 || true
amixer -c 0 cset name="I2S1_CH1 DL1_CH1" 1 >/dev/null 2>&1 || true
amixer -c 0 cset name="I2S1_CH2 DL1_CH2" 1 >/dev/null 2>&1 || true
amixer -c 0 cset name="I2S1_CH1 DL2_CH1" 1 >/dev/null 2>&1 || true
amixer -c 0 cset name="I2S1_CH2 DL2_CH2" 1 >/dev/null 2>&1 || true
amixer -c 0 cset name="Speaker Switch" 1 >/dev/null 2>&1 || true
amixer -c 0 sset "Left AW88166 Profile Set" Music >/dev/null 2>&1 || true
amixer -c 0 sset "Right AW88166 Profile Set" Music >/dev/null 2>&1 || true
amixer -c 0 sset "Left PCM" 60 >/dev/null 2>&1 || true
amixer -c 0 sset "Right PCM" 60 >/dev/null 2>&1 || true
exit 0
