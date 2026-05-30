FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}-${PV}:"

SRC_URI:append = " file://0001-qcs6490-rb3gen2-disable-wpss.patch \
                   file://0002-ar6490qc01-gl852g-usb2-hub-bringup.patch \
                   file://0003-ar6490qc01-pcie1-drop-qps615.patch \
                   file://0004-ar6490qc01-es8388-audio-codec.patch \
                   file://es8388.cfg \
                   "

KERNEL_CONFIG_FRAGMENTS:append = " ${WORKDIR}/es8388.cfg"

