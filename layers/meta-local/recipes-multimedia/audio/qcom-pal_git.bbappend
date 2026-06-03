# Remap PAL_DEVICE_OUT_WIRED_HEADPHONE GKV from Codec DMA to SPEAKER_I2S (0xA200000E)
# for ES8388 via MI2S0 PRIMARY.
#
# 0xA200000E = SPEAKER_I2S — I2S-based speaker/line output.
# A matching GKVL entry is added to acdb_cal.acdb by the qcom-acdbdata bbappend.
#
# Also fix resourcemanager.xml: set PAL_DEVICE_OUT_WIRED_HEADPHONE back_end_name
# to MI2S-LPAIF-RX-PRIMARY (ES8388 is on MI2S0, not Codec DMA).

do_install:append() {
    KV="${D}${sysconfdir}/usecaseKvManager.xml"
    RM="${D}${sysconfdir}/resourcemanager_QCS6490_RB3Gen2.xml"

    # Fix 1: device block — stock value is 0xA2000002 (HEADPHONES); change to SPEAKER_I2S
    sed -i '/<!-- DEVICERX - HEADPHONES -->/{n;s/value="0xA2000002"/value="0xA200000E"/;}' "${KV}"

    # Fix 2: devicepp DEEP_BUFFER block — change 0xA2000002 to 0xA200000E
    sed -i '/StreamType="PAL_STREAM_DEEP_BUFFER/{n;/<!-- DEVICERX/{n;s/value="0xA2000002"/value="0xA200000E"/;}}' "${KV}"

    # Fix 3: resourcemanager.xml — set WIRED_HEADPHONE out-device backend to MI2S PRIMARY
    # Structure: <id>PAL_DEVICE_OUT_WIRED_HEADPHONE</id> followed immediately by <back_end_name>
    sed -i '/<id>PAL_DEVICE_OUT_WIRED_HEADPHONE<\/id>/{n;s|<back_end_name>[^<]*</back_end_name>|<back_end_name>MI2S-LPAIF-RX-PRIMARY</back_end_name>|}' "${RM}"
}
