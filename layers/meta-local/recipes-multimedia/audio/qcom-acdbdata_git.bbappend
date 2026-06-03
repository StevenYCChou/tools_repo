FILESEXTRAPATHS:prepend := "${THISDIR}/qcom-acdbdata:"

SRC_URI:append = " file://acdb_cal.acdb"

do_install:append() {
    install -m 0644 ${WORKDIR}/acdb_cal.acdb \
        ${D}${sysconfdir}/acdbdata/qcs6490_rb3gen2_vision/acdb_cal.acdb
}
