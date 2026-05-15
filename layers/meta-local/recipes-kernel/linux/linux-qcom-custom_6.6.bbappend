FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}-${PV}:"

SRC_URI:append = " file://0001-qcs6490-rb3gen2-disable-wpss.patch"
