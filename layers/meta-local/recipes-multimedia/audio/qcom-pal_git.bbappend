# Remap PAL_DEVICE_OUT_WIRED_HEADPHONE GKV from Codec DMA (SoundWire, 0xA2000002)
# to SPEAKER_I2S (0xA200000E) for ES8388 via MI2S0 PRIMARY.
#
# 0xA200000E = SPEAKER_I2S — I2S-based speaker/line output.
# A matching GKVL entry is added to acdb_cal.acdb by the qcom-acdbdata bbappend.
#
# usecaseKvManager.xml is the generic config (from qcm6490/) loaded by PAL at runtime.
# Two substitutions are needed:
#   1. <device> block  : DEVICERX 0xA2000002 → 0xA200000E
#   2. <devicepp> DEEP_BUFFER block: DEVICERX 0xA2000002 → 0xA200000E
#
# Also fix resourcemanager.xml: set PAL_DEVICE_OUT_WIRED_HEADPHONE back_end_name
# to MI2S-LPAIF-RX-PRIMARY (ES8388 is on MI2S0, not Codec DMA).

do_install:append() {
    KV="${D}${sysconfdir}/usecaseKvManager.xml"
    RM="${D}${sysconfdir}/resourcemanager_QCS6490_RB3Gen2.xml"

    # Fix 1: device block for wired headphone — use range to stay within <device>...</device>
    sed -i '/<device id="PAL_DEVICE_OUT_WIRED_HEADSET,PAL_DEVICE_OUT_WIRED_HEADPHONE">/,/<\/device>/ \
        s/value="0xA2000002"/value="0xA200000E"/' "${KV}"

    # Fix 2: devicepp DEEP_BUFFER block for wired headphone — change 0xA2000002 to 0xA200000E
    # VOIP_RX/VOICE_CALL entries also use 0xA2000002 — target only DEEP_BUFFER StreamType.
    sed -i '/StreamType="PAL_STREAM_DEEP_BUFFER/{n;/<!-- DEVICERX/{n;s/value="0xA2000002"/value="0xA200000E"/;}}' "${KV}"

    # Fix 3: resourcemanager.xml — reroute WIRED_HEADPHONE backend from Codec DMA to MI2S PRIMARY
    sed -i '/<device name="PAL_DEVICE_OUT_WIRED_HEADPHONE">/,/<\/device>/ \
        s|<back_end_name>[^<]*</back_end_name>|<back_end_name>MI2S-LPAIF-RX-PRIMARY</back_end_name>|' "${RM}"
}
