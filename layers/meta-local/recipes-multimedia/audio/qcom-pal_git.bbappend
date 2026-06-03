# Fix resourcemanager.xml: set PAL_DEVICE_OUT_WIRED_HEADPHONE back_end_name
# to MI2S-LPAIF-RX-PRIMARY (ES8388 is on MI2S0 PRIMARY, not Codec DMA).
#
# GKV is kept as stock 0xA2000002 (HEADPHONES) — that GKV already has a valid
# MI2S PRIMARY graph in the stock ACDB (used by video-mezz with stub codec).
# Cloning HDMI_I2S entries for 0xA200000E caused SIGABRT in PAL because the
# HDMI graph topology is incompatible with MI2S PRIMARY ADSP routing.

do_install:append() {
    RM="${D}${sysconfdir}/resourcemanager_QCS6490_RB3Gen2.xml"

    # Fix: resourcemanager.xml — set WIRED_HEADPHONE out-device backend to MI2S PRIMARY
    sed -i '/<id>PAL_DEVICE_OUT_WIRED_HEADPHONE<\/id>/{n;s|<back_end_name>[^<]*</back_end_name>|<back_end_name>MI2S-LPAIF-RX-PRIMARY</back_end_name>|}' "${RM}"
}
