FILESEXTRAPATHS:prepend := "${THISDIR}/${BPN}:"

# renesas_usb_fw.mem: K2026090.mem from RB3_firmware_20190529180356-v4.zip (Linaro DB845c)
# sha256: 177560c224c73d040836b17082348036430ecf59e8a32d7736ce2b80b2634f97
SRC_URI:append = " file://renesas_usb_fw.mem"

do_install:append:qcm6490() {
	rm -f ${D}${nonarch_base_libdir}/firmware/renesas_usb_fw.mem
	install -m 0644 ${WORKDIR}/renesas_usb_fw.mem \
		${D}${nonarch_base_libdir}/firmware/renesas_usb_fw.mem
	# usb_fw UFS partition absent on AR6490QC01; prevent spurious mount failure at boot
	rm -f ${D}${systemd_unitdir}/system/local-fs.target.wants/var-usbfw.mount
}
